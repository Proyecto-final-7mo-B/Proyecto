-- =====================================================================
-- Kaizen · revierte 2026-11-28_deshacer_eliminar_editar.sql
-- Deja la guardia de la meta como estaba (solo la Escalera la cambia). Los niveles abiertos a mano y los
-- hábitos borrados no se recuperan (para eso, el respaldo de pgBackRest previo al cambio).
-- IA: asistido (Claude). Revisión: Jael Contreras.
-- =====================================================================
BEGIN;
SET search_path = kaizen, pg_temp;
SET LOCAL ROLE kaizen_owner;

REVOKE UPDATE (frecuencia_tipo, dias_semana, veces_semana) ON habito FROM kaizen_api;
DROP TRIGGER IF EXISTS trg_habito_frecuencia ON habito;
DROP FUNCTION IF EXISTS tg_habito_frecuencia();
DROP TRIGGER IF EXISTS trg_habito_00_recomendado_fijo ON habito;
DROP FUNCTION IF EXISTS tg_habito_recomendado_fijo();
DROP PROCEDURE IF EXISTS sp_cambiar_meta(region_t, uuid, uuid, numeric);
DROP PROCEDURE IF EXISTS sp_eliminar_habito(region_t, uuid, uuid, inet);
DROP PROCEDURE IF EXISTS sp_deshacer_checkin(region_t, uuid, uuid, uuid, integer);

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
    IF NEW.meta IS DISTINCT FROM OLD.meta AND pg_trigger_depth() < 2 THEN
        RAISE EXCEPTION 'La meta solo cambia al aceptar una sugerencia de la Escalera'
              USING ERRCODE = 'KZ006';
    END IF;
    RETURN NEW;
END;
$$;

COMMIT;
