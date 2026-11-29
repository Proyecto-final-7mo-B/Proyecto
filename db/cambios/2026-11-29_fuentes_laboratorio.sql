-- =====================================================================
-- Kaizen · cambios del 29-nov-2026: las fuentes del Laboratorio (F54–F58) en fuente_cientifica
--
-- El documento 09 de la investigación (Laboratorio: señal del día y perspectivas, Paso 13) agregó 5 fuentes a
-- fuentes.md el 28-nov, pero la tabla seguía con 53. Este cambio:
--   1. agrega el tema 'laboratorio' (la sección "Laboratorio: señales y perspectivas" de fuentes.md);
--   2. inserta F54–F58, copiadas de fuentes.md sin el formato Markdown.
-- Con esto GET /fuentes y "Acerca de Kaizen" muestran las 58.
--
-- Idempotente (ON CONFLICT DO NOTHING). Revertir: 2026-11-29_fuentes_laboratorio_revertir.sql
-- Pruebas: pruebas_fuentes_laboratorio.sql
-- IA: asistido (Claude). Revisión: Jael Contreras.
-- =====================================================================
BEGIN;
SET search_path = kaizen, pg_temp;
SET LOCAL ROLE kaizen_owner;

ALTER TABLE fuente_cientifica DROP CONSTRAINT IF EXISTS fuente_cientifica_tema_check;
ALTER TABLE fuente_cientifica ADD CONSTRAINT fuente_cientifica_tema_check
    CHECK (tema IN ('formacion', 'actividad', 'salud', 'educacion', 'bienestar', 'color', 'notificaciones', 'laboratorio'));

-- Generado desde fuentes.md (sección "Laboratorio: señales y perspectivas", sin el formato Markdown)
INSERT INTO fuente_cientifica (clave, tema, referencia, enlace, dato, verificada, confianza) VALUES
 ('F54', 'laboratorio', 'Shiffman, S., Stone, A. A. y Hufford, M. R. (2008). Ecological momentary assessment. Annual Review of Clinical Psychology, 4, 1–32.', '10.1146/annurev.clinpsy.3.022806.091415 · https://pubmed.ncbi.nlm.nih.gov/18509902/', 'Medir estados y conductas en el momento y en su contexto, repetidamente, evita el sesgo de recuerdo de los reportes retrospectivos', 'Sí (PubMed, 28-nov-2026)', 'Alta (revisión)'),
 ('F55', 'laboratorio', 'Russell, J. A. (1980). A circumplex model of affect. Journal of Personality and Social Psychology, 39(6), 1161–1178.', '10.1037/h0077714', 'El afecto se organiza en dos dimensiones: agrado–desagrado (valencia) y activación. Base de preguntar por ánimo y energía por separado', 'Sí (referencia, 28-nov-2026)', 'Alta (modelo clásico)'),
 ('F56', 'laboratorio', 'Liao, Y., Shonkoff, E. T. y Dunton, G. F. (2015). The acute relationships between affect, physical feeling states, and physical activity in daily life: A review of current evidence. Frontiers in Psychology, 6, 1975.', '10.3389/fpsyg.2015.01975 · https://pmc.ncbi.nlm.nih.gov/articles/PMC4688389/', '14 estudios en la vida diaria: la actividad física predijo más afecto positivo en las horas siguientes (12 estudios lo probaron) y hubo cierta evidencia de más energía; sobre el afecto negativo, inconsistente', 'Sí (resumen, 28-nov-2026)', 'Media'),
 ('F57', 'laboratorio', 'Konjarski, M., Murray, G., Lee, V. V. y Jackson, M. L. (2018). Reciprocal relationships between daily sleep and mood: A systematic review of naturalistic prospective studies. Sleep Medicine Reviews, 42, 47–58.', '10.1016/j.smrv.2018.05.005', 'La calidad del sueño se asocia de forma bastante consistente con el afecto del día siguiente; el efecto inverso es menos claro', 'Parcial (referencia verificada; el hallazgo, por citas de estudios posteriores)', 'Media'),
 ('F58', 'laboratorio', 'Choe, E. K., Lee, N. B., Lee, B., Pratt, W. y Kientz, J. A. (2014). Understanding quantified-selfers'' practices in collecting and exploring personal data. CHI ''14, 1143–1152.', '10.1145/2556288.2557372', 'En 52 charlas de Quantified Self, errores comunes: registrar demasiado, sin contexto ni disparadores, y sin rigor científico al interpretar', 'Sí (28-nov-2026)', 'Media')
ON CONFLICT (clave) DO NOTHING;

COMMIT;
