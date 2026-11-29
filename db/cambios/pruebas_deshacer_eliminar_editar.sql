-- =====================================================================
-- Kaizen · pruebas de 2026-11-28_deshacer_eliminar_editar.sql
-- (deshacer un check-in, eliminar un hábito, recomendados con subcategoría fija, meta y frecuencia editables)
-- Uso: psql -X -v ON_ERROR_STOP=1 -U postgres -d kaizen -f pruebas_deshacer_eliminar_editar.sql
-- Corre en una transacción que se revierte: no deja datos.
-- =====================================================================
\set QUIET on
\pset format unaligned
\pset tuples_only on
SET client_min_messages = notice;
BEGIN;
SET LOCAL search_path = kaizen, pg_temp;

CREATE FUNCTION pg_temp.ok(p_cond boolean, p_nombre text) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
    IF p_cond IS NOT TRUE THEN RAISE EXCEPTION 'FALLA: %', p_nombre; END IF;
    RAISE NOTICE 'OK   %', p_nombre;
END $$;
CREATE FUNCTION pg_temp.espera_error(p_sql text, p_estado text, p_nombre text) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
    BEGIN
        EXECUTE p_sql;
    EXCEPTION WHEN OTHERS THEN
        IF SQLSTATE = p_estado THEN RAISE NOTICE 'OK   % -> % (%)', p_nombre, p_estado, SQLERRM; RETURN; END IF;
        RAISE EXCEPTION 'FALLA: % -> se esperaba %, llegó % (%)', p_nombre, p_estado, SQLSTATE, SQLERRM;
    END;
    RAISE EXCEPTION 'FALLA: % -> se esperaba el error % y no hubo error', p_nombre, p_estado;
END $$;
-- Un hábito diario de pasos creado hace p_dias, cumplido de -p_dias a -1 (hoy queda pendiente)
CREATE FUNCTION pg_temp.habito_con_racha(p_usuario uuid, p_dias integer) RETURNS uuid LANGUAGE plpgsql AS $$
DECLARE v uuid := gen_random_uuid();
BEGIN
    INSERT INTO kaizen.habito (id, region, usuario_id, subcategoria_id, nombre, frecuencia_tipo, meta, unidad, fecha_creacion)
    VALUES (v, 'MX-NORTE', p_usuario, (SELECT id FROM kaizen.subcategoria WHERE clave = 'pasos'), 'Pasos', 'diaria',
            8000, 'pasos', now() - make_interval(days => p_dias));
    INSERT INTO kaizen.registro (id, region, habito_id, usuario_id, fecha, cumplido, origen)
    SELECT gen_random_uuid(), 'MX-NORTE', v, p_usuario, current_date - d, true, 'manual'
      FROM generate_series(1, p_dias) d;
    RETURN v;
END $$;
CREATE FUNCTION pg_temp.racha(p_habito uuid) RETURNS integer LANGUAGE sql AS
    $$ SELECT racha_actual FROM kaizen.v_racha_vigente WHERE region = 'MX-NORTE' AND habito_id = p_habito $$;
CREATE FUNCTION pg_temp.como_api(p_usuario text) RETURNS void LANGUAGE sql AS
    $$ SELECT set_config('kaizen.usuario_id', p_usuario, true) $$;
GRANT EXECUTE ON FUNCTION pg_temp.ok(boolean, text), pg_temp.espera_error(text, text, text), pg_temp.racha(uuid),
      pg_temp.como_api(text) TO PUBLIC;

SELECT set_config('t.u', 'cdcdcdcd-0000-4000-8000-0000000000cc', false),
       set_config('t.o', 'cececece-0000-4000-8000-0000000000ce', false) \g /dev/null
SET LOCAL ROLE kaizen_api;
CALL sp_registrar_usuario(current_setting('t.u')::uuid, repeat('7',64), 'Úrsula', 'ursula@prueba.mx',
     '$argon2id$v=19$m=65536,t=3,p=4$c2FsdA$aGFzaA', 'MX', 'SON', false, NULL, NULL);
CALL sp_registrar_usuario(current_setting('t.o')::uuid, repeat('8',64), 'Óscar', 'oscar@prueba.mx',
     '$argon2id$v=19$m=65536,t=3,p=4$c2FsdA$aGFzaA', 'MX', 'SON', false, NULL, NULL);
RESET ROLE;

-- =====================================================================
\echo '--- 1. Deshacer un check-in (el caso de las pruebas del 28-nov)'
-- =====================================================================
SELECT set_config('t.h', pg_temp.habito_con_racha(current_setting('t.u')::uuid, 9)::text, false) \g /dev/null
SELECT set_config('t.hoy', gen_random_uuid()::text, false) \g /dev/null
SELECT pg_temp.ok(pg_temp.racha(current_setting('t.h')::uuid) = 9, 'racha de 9 días; hoy pendiente');

SET LOCAL ROLE kaizen_api;
SELECT pg_temp.como_api(current_setting('t.u')) \g /dev/null
CALL sp_registrar_checkin('MX-NORTE', current_setting('t.u')::uuid, current_setting('t.hoy')::uuid,
     current_setting('t.h')::uuid, current_date, true, 8000, 'rapido', NULL);
RESET ROLE;
SELECT pg_temp.ok(pg_temp.racha(current_setting('t.h')::uuid) = 10, 'marcar hoy: 10');

-- Lo que hacía la app al desmarcar: cumplido=false. Es una falla de hoy y gasta el protector de la semana.
SET LOCAL ROLE kaizen_api;
SELECT pg_temp.como_api(current_setting('t.u')) \g /dev/null
CALL sp_registrar_checkin('MX-NORTE', current_setting('t.u')::uuid, current_setting('t.hoy')::uuid,
     current_setting('t.h')::uuid, current_date, false, NULL, 'rapido', NULL);
RESET ROLE;
SELECT pg_temp.ok((SELECT ultimo_protegido = current_date FROM racha WHERE habito_id = current_setting('t.h')::uuid),
                  'antes del cambio: "desmarcar" con cumplido=false gastaba el protector de hoy');

-- Deshacer: borra el check-in; hoy vuelve a estar pendiente y el protector no se gasta
SET LOCAL ROLE kaizen_api;
SELECT pg_temp.como_api(current_setting('t.u')) \g /dev/null
CALL sp_deshacer_checkin('MX-NORTE', current_setting('t.u')::uuid, current_setting('t.h')::uuid,
     current_setting('t.hoy')::uuid, NULL);
RESET ROLE;
SELECT pg_temp.ok(NOT EXISTS (SELECT 1 FROM registro WHERE id = current_setting('t.hoy')::uuid), 'deshacer borra el check-in');
SELECT pg_temp.ok(pg_temp.racha(current_setting('t.h')::uuid) = 9, 'la racha vuelve a 9 (hoy pendiente)');
SELECT pg_temp.ok((SELECT ultimo_protegido IS DISTINCT FROM current_date FROM racha
                    WHERE habito_id = current_setting('t.h')::uuid), 'y el protector de la semana queda libre');

-- Devuelve la racha que debe mostrar la app, y reenviar el mismo "deshacer" no es error (cola sin conexión)
DO $$
DECLARE r integer;
BEGIN
    SET LOCAL ROLE kaizen_api;
    PERFORM set_config('kaizen.usuario_id', current_setting('t.u'), true);
    CALL kaizen.sp_deshacer_checkin('MX-NORTE', current_setting('t.u')::uuid, current_setting('t.h')::uuid,
                                    current_setting('t.hoy')::uuid, r);
    RESET ROLE;
    PERFORM pg_temp.ok(r = 9, 'reenviar el mismo "deshacer" responde la racha (9) sin error');
END $$;

SELECT pg_temp.espera_error(format($$CALL kaizen.sp_deshacer_checkin('MX-NORTE', %L, %L, %L, NULL)$$,
       current_setting('t.o'), current_setting('t.h'), gen_random_uuid()), 'KZ004',
       'deshacer en un hábito ajeno: no encontrado');
-- Un día anterior también se puede deshacer
SELECT set_config('t.r5', (SELECT id FROM registro WHERE habito_id = current_setting('t.h')::uuid
                            AND fecha = current_date - 5)::text, false) \g /dev/null
CALL sp_deshacer_checkin('MX-NORTE', current_setting('t.u')::uuid, current_setting('t.h')::uuid,
     current_setting('t.r5')::uuid, NULL);
SELECT pg_temp.ok(NOT EXISTS (SELECT 1 FROM registro WHERE id = current_setting('t.r5')::uuid)
                  AND (SELECT racha_actual FROM racha WHERE habito_id = current_setting('t.h')::uuid)
                      = (SELECT racha_actual FROM fn_rachas('MX-NORTE', current_setting('t.h')::uuid)),
                  'deshacer un día anterior recalcula la racha con fn_rachas');

-- =====================================================================
\echo '--- 2. Eliminar un hábito'
-- =====================================================================
SELECT set_config('t.e', pg_temp.habito_con_racha(current_setting('t.u')::uuid, 5)::text, false) \g /dev/null
INSERT INTO sugerencia_ajuste (region, habito_id, tipo, meta_actual, meta_propuesta, cumplimiento_14d, estado)
VALUES ('MX-NORTE', current_setting('t.e')::uuid, 'subir', 8000, 8500, 100, 'pendiente');
INSERT INTO logro_usuario (region, usuario_id, logro_clave, habito_id)
VALUES ('MX-NORTE', current_setting('t.u')::uuid, 'capsula_abierta', current_setting('t.e')::uuid);
SELECT pg_temp.espera_error(format($$CALL kaizen.sp_eliminar_habito('MX-NORTE', %L, %L)$$,
       current_setting('t.o'), current_setting('t.e')), 'KZ004', 'eliminar un hábito ajeno: no encontrado');
SET LOCAL ROLE kaizen_api;
SELECT pg_temp.como_api(current_setting('t.u')) \g /dev/null
SELECT pg_temp.espera_error(format($$DELETE FROM kaizen.habito WHERE id = %L$$, current_setting('t.e')), '42501',
       'la API no borra hábitos con DELETE: solo con el procedimiento');
CALL sp_eliminar_habito('MX-NORTE', current_setting('t.u')::uuid, current_setting('t.e')::uuid, '10.10.0.1');
RESET ROLE;
SELECT pg_temp.ok(NOT EXISTS (SELECT 1 FROM habito WHERE id = current_setting('t.e')::uuid), 'el hábito ya no existe');
SELECT pg_temp.ok(NOT EXISTS (SELECT 1 FROM registro WHERE habito_id = current_setting('t.e')::uuid)
                  AND NOT EXISTS (SELECT 1 FROM racha WHERE habito_id = current_setting('t.e')::uuid)
                  AND NOT EXISTS (SELECT 1 FROM nivel_habito WHERE habito_id = current_setting('t.e')::uuid)
                  AND NOT EXISTS (SELECT 1 FROM sugerencia_ajuste WHERE habito_id = current_setting('t.e')::uuid),
                  'se borran en cascada sus check-ins, racha, niveles y sugerencias');
SELECT pg_temp.ok(EXISTS (SELECT 1 FROM logro_usuario WHERE habito_id = current_setting('t.e')::uuid),
                  'los logros ya ganados se quedan');
SELECT pg_temp.ok(EXISTS (SELECT 1 FROM bitacora_auditoria WHERE accion = 'habito.eliminacion'
                           AND recurso = 'habito/' || current_setting('t.e')), 'queda en la bitácora');

-- =====================================================================
\echo '--- 3. Recomendados: subcategoría, categoría y unidad fijas; personalizados: todo'
-- =====================================================================
SET LOCAL ROLE kaizen_api;
SELECT pg_temp.como_api(current_setting('t.u')) \g /dev/null
INSERT INTO habito (region, usuario_id, recomendacion_id)
VALUES ('MX-NORTE', current_setting('t.u')::uuid, (SELECT id FROM habito_recomendado WHERE clave = 'caminar_rapido'));
RESET ROLE;
SELECT set_config('t.rec', (SELECT id FROM habito WHERE usuario_id = current_setting('t.u')::uuid
                             AND recomendacion_id IS NOT NULL)::text, false) \g /dev/null
SET LOCAL ROLE kaizen_api;
SELECT pg_temp.como_api(current_setting('t.u')) \g /dev/null
SELECT pg_temp.espera_error(format($$UPDATE kaizen.habito SET subcategoria_id = (SELECT id FROM kaizen.subcategoria WHERE clave = 'vigoroso') WHERE id = %L$$,
       current_setting('t.rec')), 'KZ019', 'recomendado: no cambia de subcategoría');
SELECT pg_temp.espera_error(format($$UPDATE kaizen.habito SET unidad = 'h' WHERE id = %L$$, current_setting('t.rec')),
       'KZ019', 'recomendado: no cambia de unidad');
UPDATE habito SET nombre = 'Caminar con Lucía', prioridad = 1, intencion = 'Después de comer',
       frecuencia_tipo = 'dias_semana', dias_semana = 31
 WHERE id = current_setting('t.rec')::uuid;
RESET ROLE;
SELECT pg_temp.ok((SELECT nombre = 'Caminar con Lucía' AND prioridad = 1 AND dias_semana = 31 FROM habito
                    WHERE id = current_setting('t.rec')::uuid),
                  'recomendado: sí cambian nombre, prioridad, intención y días');
SET LOCAL ROLE kaizen_api;
SELECT pg_temp.como_api(current_setting('t.u')) \g /dev/null
UPDATE habito SET subcategoria_id = (SELECT id FROM subcategoria WHERE clave = 'vigoroso'), unidad = 'min'
 WHERE id = current_setting('t.h')::uuid;
RESET ROLE;
SELECT pg_temp.ok((SELECT s.clave FROM habito h JOIN subcategoria s ON s.id = h.subcategoria_id
                    WHERE h.id = current_setting('t.h')::uuid) = 'vigoroso',
                  'personalizado: sí cambia de subcategoría y unidad (pasos/pasos → vigoroso/min)');
SELECT pg_temp.espera_error(format($$UPDATE kaizen.habito SET unidad = 'L' WHERE id = %L$$, current_setting('t.h')),
       'KZ016', 'personalizado: la unidad nueva debe estar permitida en su subcategoría');

-- =====================================================================
\echo '--- 4. Cambiar la meta a mano'
-- =====================================================================
SELECT set_config('t.m', pg_temp.habito_con_racha(current_setting('t.u')::uuid, 20)::text, false) \g /dev/null
UPDATE nivel_habito SET vigente_desde = current_date - 20 WHERE habito_id = current_setting('t.m')::uuid;
INSERT INTO sugerencia_ajuste (region, habito_id, tipo, meta_actual, meta_propuesta, cumplimiento_14d, estado)
VALUES ('MX-NORTE', current_setting('t.m')::uuid, 'subir', 8000, 8500, 100, 'pendiente');
SET LOCAL ROLE kaizen_api;
SELECT pg_temp.como_api(current_setting('t.u')) \g /dev/null
SELECT pg_temp.espera_error(format($$UPDATE kaizen.habito SET meta = 9000 WHERE id = %L$$, current_setting('t.m')),
       '42501', 'la API no cambia la meta con UPDATE: solo con sp_cambiar_meta');
SELECT pg_temp.espera_error(format($$CALL kaizen.sp_cambiar_meta('MX-NORTE', %L, %L, 0.5)$$,
       current_setting('t.u'), current_setting('t.m')), 'KZ011', 'meta fuera del rango de la unidad');
SELECT pg_temp.espera_error(format($$CALL kaizen.sp_cambiar_meta('MX-NORTE', %L, %L, 9000)$$,
       current_setting('t.o'), current_setting('t.m')), 'KZ004', 'meta de un hábito ajeno: no encontrado');
CALL sp_cambiar_meta('MX-NORTE', current_setting('t.u')::uuid, current_setting('t.m')::uuid, 9000);
RESET ROLE;
SELECT pg_temp.ok((SELECT meta = 9000 FROM habito WHERE id = current_setting('t.m')::uuid), 'la meta del hábito es 9000');
SELECT pg_temp.ok((SELECT count(*) = 2 AND bool_or(nivel = 2 AND vigente_hasta IS NULL AND vigente_desde = current_date)
                          AND bool_or(nivel = 1 AND vigente_hasta = current_date)
                     FROM nivel_habito WHERE habito_id = current_setting('t.m')::uuid),
                  'abre el nivel 2 desde hoy y cierra el 1');
SELECT pg_temp.ok((SELECT estado = 'expirada' FROM sugerencia_ajuste WHERE habito_id = current_setting('t.m')::uuid),
                  'la sugerencia pendiente de la Escalera expira');
CALL sp_cambiar_meta('MX-NORTE', current_setting('t.u')::uuid, current_setting('t.m')::uuid, 9500);
SELECT pg_temp.ok((SELECT count(*) = 2 AND max(meta_valor) FILTER (WHERE vigente_hasta IS NULL) = 9500
                     FROM nivel_habito WHERE habito_id = current_setting('t.m')::uuid)
                  AND (SELECT meta = 9500 FROM habito WHERE id = current_setting('t.m')::uuid),
                  'otro cambio el mismo día corrige el nivel de hoy (no abre otro)');
CALL sp_cambiar_meta('MX-NORTE', current_setting('t.u')::uuid, current_setting('t.m')::uuid, 9500);
SELECT pg_temp.ok((SELECT count(*) FROM bitacora_auditoria WHERE accion = 'habito.meta_manual'
                    AND recurso = 'habito/' || current_setting('t.m')) = 2, 'la misma meta no hace nada (2 en la bitácora)');

-- =====================================================================
\echo '--- 5. Cambiar la frecuencia'
-- =====================================================================
-- Diario cumplido de lunes a viernes: con frecuencia L–V la racha no se rompe en los fines de semana
SELECT set_config('t.f', gen_random_uuid()::text, false) \g /dev/null
INSERT INTO habito (id, region, usuario_id, subcategoria_id, nombre, frecuencia_tipo, meta, unidad, fecha_creacion)
VALUES (current_setting('t.f')::uuid, 'MX-NORTE', current_setting('t.u')::uuid,
        (SELECT id FROM subcategoria WHERE clave = 'pasos'), 'Pasos L–V', 'diaria', 8000, 'pasos', now() - interval '30 days');
INSERT INTO registro (id, region, habito_id, usuario_id, fecha, cumplido, origen)
SELECT gen_random_uuid(), 'MX-NORTE', current_setting('t.f')::uuid, current_setting('t.u')::uuid, d::date, true, 'manual'
  FROM generate_series(current_date - 28, current_date - 1, interval '1 day') d
 WHERE extract(isodow FROM d) <= 5;
SELECT set_config('t.antes', (SELECT racha_actual FROM racha WHERE habito_id = current_setting('t.f')::uuid)::text, false) \g /dev/null
SET LOCAL ROLE kaizen_api;
SELECT pg_temp.como_api(current_setting('t.u')) \g /dev/null
SELECT pg_temp.espera_error(format($$UPDATE kaizen.habito SET dias_semana = 31 WHERE id = %L$$, current_setting('t.f')),
       '23514', 'frecuencia incoherente (días con tipo diaria): la rechaza el CHECK');
UPDATE habito SET frecuencia_tipo = 'dias_semana', dias_semana = 31 WHERE id = current_setting('t.f')::uuid;
RESET ROLE;
SELECT pg_temp.ok((SELECT racha_actual FROM racha WHERE habito_id = current_setting('t.f')::uuid)
                      = (SELECT racha_actual FROM fn_rachas('MX-NORTE', current_setting('t.f')::uuid))
                  AND (SELECT racha_actual FROM racha WHERE habito_id = current_setting('t.f')::uuid)
                      > current_setting('t.antes')::integer,
                  'la racha se recalcula con la frecuencia nueva (L–V: ya no la rompen los fines de semana)');

-- =====================================================================
\echo '--- 6. Permisos'
-- =====================================================================
SELECT pg_temp.ok(has_function_privilege('kaizen_api', 'kaizen.sp_deshacer_checkin(kaizen.region_t, uuid, uuid, uuid, integer)', 'EXECUTE')
                  AND has_function_privilege('kaizen_api', 'kaizen.sp_eliminar_habito(kaizen.region_t, uuid, uuid, inet)', 'EXECUTE')
                  AND has_function_privilege('kaizen_api', 'kaizen.sp_cambiar_meta(kaizen.region_t, uuid, uuid, numeric)', 'EXECUTE'),
                  'kaizen_api ejecuta los 3 procedimientos');
SELECT pg_temp.ok(NOT has_function_privilege('public', 'kaizen.sp_eliminar_habito(kaizen.region_t, uuid, uuid, inet)', 'EXECUTE')
                  AND NOT has_function_privilege('kaizen_etl', 'kaizen.sp_deshacer_checkin(kaizen.region_t, uuid, uuid, uuid, integer)', 'EXECUTE')
                  AND NOT has_function_privilege('kaizen_tareas', 'kaizen.sp_cambiar_meta(kaizen.region_t, uuid, uuid, numeric)', 'EXECUTE'),
                  'PUBLIC, kaizen_etl y kaizen_tareas no');
SELECT pg_temp.ok(has_column_privilege('kaizen_api', 'kaizen.habito', 'dias_semana', 'UPDATE')
                  AND NOT has_column_privilege('kaizen_api', 'kaizen.habito', 'meta', 'UPDATE')
                  AND NOT has_column_privilege('kaizen_api', 'kaizen.habito', 'recomendacion_id', 'UPDATE'),
                  'kaizen_api actualiza la frecuencia, pero no la meta ni la recomendación');

ROLLBACK;
