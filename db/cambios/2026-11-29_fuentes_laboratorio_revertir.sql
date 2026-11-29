-- =====================================================================
-- Kaizen · revierte 2026-11-29_fuentes_laboratorio.sql: quita F54–F58 y el tema 'laboratorio'.
-- IA: asistido (Claude). Revisión: Jael Contreras.
-- =====================================================================
BEGIN;
SET search_path = kaizen, pg_temp;
SET LOCAL ROLE kaizen_owner;

DELETE FROM fuente_cientifica WHERE clave IN ('F54', 'F55', 'F56', 'F57', 'F58');
ALTER TABLE fuente_cientifica DROP CONSTRAINT IF EXISTS fuente_cientifica_tema_check;
ALTER TABLE fuente_cientifica ADD CONSTRAINT fuente_cientifica_tema_check
    CHECK (tema IN ('formacion', 'actividad', 'salud', 'educacion', 'bienestar', 'color', 'notificaciones'));

COMMIT;
