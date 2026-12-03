# Decisión 025: ETL en el HomeLab con seudónimo y k ≥ 5

- **Estado:** Vigente · 28-nov-2026
- **Responsable:** Jael Dantez Contreras Estrada

## Contexto

La analítica (Laboratorio e indicadores) no debe exponer datos personales y no debe cargar al primario.

## Alternativas consideradas

- Calcular la analítica en la API en cada petición: carga al primario y datos personales en tránsito.

## Decisión

Un contenedor sin privilegios en el HomeLab, cada 3 h, lee de una réplica con un rol sin columnas personales, limpia con pandas, seudonimiza con HMAC (`usuario_sdn`) y deja en MongoDB documentos listos (un `panel_admin` con todo el panel). Todo agregado exige al menos 5 usuarios.

## Consecuencias

- La API solo lee un documento: menos piezas y menos superficie.
- Si el HomeLab está apagado, el panel muestra los últimos datos y la app sigue funcionando.
