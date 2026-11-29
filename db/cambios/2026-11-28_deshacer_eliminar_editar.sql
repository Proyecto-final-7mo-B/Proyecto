-- =====================================================================
-- Kaizen · cambios del 28-nov-2026 (pruebas de Jael con la app contra nodo1)
--
-- 1. Deshacer un check-in: sp_deshacer_checkin. Desmarcar en la app mandaba cumplido=false, que la base
--    cuenta como "hoy no lo cumplí": gastaba el protector o rompía la racha (pasó con rachas de 59 y 31
--    días). Deshacer BORRA el check-in y el día vuelve a estar pendiente. Un cumplido=false explícito
--    sigue significando "no lo hice".
-- 2. Eliminar un hábito: sp_eliminar_habito. Reemplaza a "archivar" en la app. Borra en cascada sus
--    check-ins, racha, niveles, sugerencias y cápsulas; los logros ya ganados se quedan.
-- 3. Editar un hábito:
--    - Recomendados (recomendacion_id): la subcategoría (y con ella la categoría) y la unidad son fijas
--      (KZ019 habito-recomendado). Personalizados: todo se puede cambiar.
--    - La meta se puede cambiar a mano con sp_cambiar_meta: abre un nivel nuevo (o corrige el de hoy),
--      valida el rango de la unidad y expira la sugerencia pendiente de la Escalera.
--    - La frecuencia se puede cambiar (UPDATE de frecuencia_tipo, dias_semana, veces_semana): la racha se
--      recalcula con la frecuencia nueva y expira la sugerencia pendiente.
--
-- Idempotente en lo posible (CREATE OR REPLACE / DROP IF EXISTS). Revertir: 2026-11-28_deshacer_eliminar_editar_revertir.sql
-- Pruebas: pruebas_deshacer_eliminar_editar.sql
-- IA: asistido (Claude). Revisión: Jael Contreras.
-- =====================================================================
BEGIN;
SET search_path = kaizen, pg_temp;
SET LOCAL ROLE kaizen_owner;

-- ---------------------------------------------------------------------
-- 1. Deshacer un check-in
-- ---------------------------------------------------------------------
-- Pide el hábito además del id del check-in para poder responder la racha aunque el check-in ya no
-- exista (idempotente: la cola sin conexión puede reenviar el mismo "deshacer").
CREATE OR REPLACE PROCEDURE sp_deshacer_checkin(
    p_region   region_t,
    p_usuario  uuid,
    p_habito   uuid,
    p_id       uuid,
    INOUT p_racha_actual integer DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = kaizen, pg_temp
AS $$
BEGIN
    -- anti-IDOR: mismo error si el hábito no existe o es de otro usuario
    PERFORM 1 FROM habito WHERE region = p_region AND id = p_habito AND usuario_id = p_usuario;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Hábito no encontrado' USING ERRCODE = 'KZ004';
    END IF;

    -- Si ya no existe (reenvío), no es error. El trigger de registro recalcula la racha.
    DELETE FROM registro
     WHERE region = p_region AND id = p_id AND habito_id = p_habito AND usuario_id = p_usuario;

    -- La racha que ve la app: la vigente (hoy queda pendiente, no fallado)
    SELECT racha_actual INTO p_racha_actual
      FROM v_racha_vigente WHERE region = p_region AND habito_id = p_habito;
    p_racha_actual := coalesce(p_racha_actual, 0);
END;
$$;

-- ---------------------------------------------------------------------
-- 2. Eliminar un hábito
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_eliminar_habito(
    p_region  region_t,
    p_usuario uuid,
    p_habito  uuid,
    p_ip      inet DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = kaizen, pg_temp
AS $$
BEGIN
    DELETE FROM habito WHERE region = p_region AND id = p_habito AND usuario_id = p_usuario;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Hábito no encontrado' USING ERRCODE = 'KZ004';
    END IF;
    PERFORM fn_auditar(p_usuario, p_region, 'habito.eliminacion', 'habito/' || p_habito, 'exito', p_ip);
END;
$$;

-- ---------------------------------------------------------------------
-- 3a. Hábitos recomendados: subcategoría y unidad fijas (KZ019)
-- ---------------------------------------------------------------------
-- Se llama "00_" para correr antes que trg_habito_0_recomendacion y trg_habito_a_subcategoria
-- (los BEFORE de la misma tabla se disparan en orden alfabético).
CREATE OR REPLACE FUNCTION tg_habito_recomendado_fijo() RETURNS trigger
LANGUAGE plpgsql
SET search_path = kaizen, pg_temp
AS $$
BEGIN
    IF OLD.recomendacion_id IS NOT NULL
       AND (NEW.subcategoria_id IS DISTINCT FROM OLD.subcategoria_id
            OR NEW.categoria_id IS DISTINCT FROM OLD.categoria_id
            OR NEW.unidad IS DISTINCT FROM OLD.unidad) THEN
        RAISE EXCEPTION 'Un hábito recomendado conserva su categoría, subcategoría y unidad'
              USING ERRCODE = 'KZ019';
    END IF;
    RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS trg_habito_00_recomendado_fijo ON habito;
CREATE TRIGGER trg_habito_00_recomendado_fijo BEFORE UPDATE OF subcategoria_id, categoria_id, unidad ON habito
    FOR EACH ROW EXECUTE FUNCTION tg_habito_recomendado_fijo();

-- ---------------------------------------------------------------------
-- 3b. Cambiar la meta a mano
-- ---------------------------------------------------------------------
-- habito.meta sigue sin poder cambiarse con un UPDATE directo (tg_habito_guardia): la fuente de verdad son
-- los niveles. Este procedimiento abre un nivel nuevo con la meta elegida (o corrige el que empezó hoy, para
-- no dejar varios escalones el mismo día) y trg_nivel_sincroniza_meta copia la meta al hábito.
CREATE OR REPLACE PROCEDURE sp_cambiar_meta(
    p_region  region_t,
    p_usuario uuid,
    p_habito  uuid,
    p_meta    numeric)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = kaizen, pg_temp
AS $$
DECLARE
    h record;
    u record;
    n record;
BEGIN
    SELECT * INTO h FROM habito
     WHERE region = p_region AND id = p_habito AND usuario_id = p_usuario
       FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Hábito no encontrado' USING ERRCODE = 'KZ004';
    END IF;
    IF p_meta IS NULL OR p_meta = h.meta THEN
        RETURN;                                          -- nada que cambiar
    END IF;
    SELECT minimo, maximo INTO u FROM unidad_subcategoria
     WHERE subcategoria_id = h.subcategoria_id AND unidad = h.unidad;
    IF FOUND AND p_meta NOT BETWEEN u.minimo AND u.maximo THEN
        RAISE EXCEPTION 'La meta debe estar entre % y % %', u.minimo, u.maximo, h.unidad USING ERRCODE = 'KZ011';
    END IF;
    IF p_meta <= 0 THEN
        RAISE EXCEPTION 'La meta debe ser mayor que 0' USING ERRCODE = 'KZ011';
    END IF;

    SELECT * INTO n FROM nivel_habito
     WHERE region = p_region AND habito_id = p_habito AND vigente_hasta IS NULL;
    IF FOUND AND n.vigente_desde = current_date THEN
        UPDATE nivel_habito SET meta_valor = p_meta WHERE region = p_region AND id = n.id;
        UPDATE habito SET meta = p_meta WHERE region = p_region AND id = p_habito;   -- (profundidad 2 en la guardia)
    ELSE
        INSERT INTO nivel_habito (region, habito_id, nivel, meta_valor, vigente_desde)
        VALUES (p_region, p_habito, coalesce(n.nivel, 0) + 1, p_meta, current_date);
    END IF;

    -- La sugerencia pendiente se calculó con la meta anterior: ya no aplica
    UPDATE sugerencia_ajuste SET estado = 'expirada'
     WHERE region = p_region AND habito_id = p_habito AND estado = 'pendiente';

    PERFORM fn_auditar(p_usuario, p_region, 'habito.meta_manual', 'habito/' || p_habito, 'exito', NULL);
END;
$$;

-- La guardia deja cambiar habito.meta desde un trigger (profundidad ≥ 2) o desde un procedimiento del dueño
-- del esquema: sp_cambiar_meta es SECURITY DEFINER (current_user = kaizen_owner) y actualiza directo cuando
-- corrige el nivel de hoy. La API (kaizen_api) sigue sin poder cambiar la meta con un UPDATE.
CREATE OR REPLACE FUNCTION tg_habito_guardia() RETURNS trigger
LANGUAGE plpgsql
SET search_path = kaizen, pg_temp
AS $$
BEGIN
    IF (NEW.region, NEW.id, NEW.usuario_id, NEW.fecha_creacion)
       IS DISTINCT FROM (OLD.region, OLD.id, OLD.usuario_id, OLD.fecha_creacion) THEN
        RAISE EXCEPTION 'Región, dueño y fecha de creación del hábito son inmutables'
              USING ERRCODE = 'KZ006';
    END IF;
    IF NEW.meta IS DISTINCT FROM OLD.meta AND pg_trigger_depth() < 2
       AND current_user <> 'kaizen_owner' THEN
        RAISE EXCEPTION 'La meta cambia con la Escalera o con sp_cambiar_meta'
              USING ERRCODE = 'KZ006';
    END IF;
    RETURN NEW;
END;
$$;

-- ---------------------------------------------------------------------
-- 3c. Cambiar la frecuencia: la racha se recalcula y expira la sugerencia pendiente
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION tg_habito_frecuencia() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = kaizen, pg_temp
AS $$
BEGIN
    IF (NEW.frecuencia_tipo, NEW.dias_semana, NEW.veces_semana)
       IS NOT DISTINCT FROM (OLD.frecuencia_tipo, OLD.dias_semana, OLD.veces_semana) THEN
        RETURN NULL;
    END IF;
    UPDATE racha r
       SET racha_actual = c.racha_actual, racha_maxima = c.racha_maxima, ultima_fecha = c.ultima_fecha,
           ultimo_protegido = c.ultimo_protegido, actualizada_en = now()
      FROM fn_rachas(NEW.region, NEW.id) c
     WHERE r.region = NEW.region AND r.habito_id = NEW.id;
    UPDATE sugerencia_ajuste SET estado = 'expirada'
     WHERE region = NEW.region AND habito_id = NEW.id AND estado = 'pendiente';
    RETURN NULL;
END;
$$;
DROP TRIGGER IF EXISTS trg_habito_frecuencia ON habito;
CREATE TRIGGER trg_habito_frecuencia AFTER UPDATE OF frecuencia_tipo, dias_semana, veces_semana ON habito
    FOR EACH ROW EXECUTE FUNCTION tg_habito_frecuencia();

-- ---------------------------------------------------------------------
-- 4. Permisos (como kaizen_owner, dueño de los objetos)
-- ---------------------------------------------------------------------
REVOKE ALL ON PROCEDURE sp_deshacer_checkin(region_t, uuid, uuid, uuid, integer),
                        sp_eliminar_habito(region_t, uuid, uuid, inet),
                        sp_cambiar_meta(region_t, uuid, uuid, numeric) FROM PUBLIC;
GRANT EXECUTE ON PROCEDURE sp_deshacer_checkin(region_t, uuid, uuid, uuid, integer),
                           sp_eliminar_habito(region_t, uuid, uuid, inet),
                           sp_cambiar_meta(region_t, uuid, uuid, numeric) TO kaizen_api;
GRANT UPDATE (frecuencia_tipo, dias_semana, veces_semana) ON habito TO kaizen_api;

COMMIT;
