-- =====================================================================
-- Kaizen · pruebas de 2026-11-29_fuentes_laboratorio.sql (F54–F58 y el tema 'laboratorio')
-- Uso: psql -X -v ON_ERROR_STOP=1 -U postgres -d kaizen -f pruebas_fuentes_laboratorio.sql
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

\echo '--- Fuentes del Laboratorio (29-nov)'
SELECT pg_temp.ok((SELECT count(*) FROM fuente_cientifica) = 58, 'la tabla tiene las 58 fuentes de fuentes.md');
SELECT pg_temp.ok((SELECT count(*) FROM fuente_cientifica WHERE tema = 'laboratorio') = 5, 'F54–F58 con el tema laboratorio');
SELECT pg_temp.ok((SELECT string_agg(clave, ',' ORDER BY clave) FROM fuente_cientifica WHERE tema = 'laboratorio')
                  = 'F54,F55,F56,F57,F58', 'son exactamente F54 a F58');
SELECT pg_temp.ok((SELECT referencia LIKE 'Russell, J. A. (1980). A circumplex model of affect.%' FROM fuente_cientifica WHERE clave = 'F55'),
                  'F55 es Russell (1980), sin el formato Markdown');
SELECT pg_temp.ok((SELECT referencia LIKE '%quantified-selfers'' practices%' FROM fuente_cientifica WHERE clave = 'F58'),
                  'F58 conserva el apóstrofo');
SELECT pg_temp.ok(fn_fuentes_validas('F54, F58'), 'fn_fuentes_validas acepta las claves nuevas');
SELECT pg_temp.ok(NOT fn_fuentes_validas('F59'), 'una clave que no existe sigue siendo inválida');
SELECT pg_temp.espera_error($$INSERT INTO kaizen.fuente_cientifica (clave, tema, referencia, enlace, dato, verificada, confianza)
                              VALUES ('F99', 'otro', 'Referencia de prueba', 'https://x.y', 'Dato de prueba', 'Sí', 'Alta')$$,
                            '23514', 'un tema que no existe sigue rechazado');
SELECT pg_temp.ok(has_table_privilege('kaizen_api', 'kaizen.fuente_cientifica', 'SELECT'), 'la API puede leerlas (GET /fuentes)');
SELECT pg_temp.ok(NOT has_table_privilege('kaizen_api', 'kaizen.fuente_cientifica', 'INSERT'), 'la API no puede escribirlas');

ROLLBACK;
