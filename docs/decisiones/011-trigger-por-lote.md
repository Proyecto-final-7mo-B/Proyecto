# Decisión 011: Validación de check-ins por sentencia

- **Estado:** Vigente · 2.ª entrega
- **Responsable:** Jael Dantez Contreras Estrada

## Contexto

La primera versión de T2 validaba cada fila con una consulta a `habito`; con 71,297 registros esa consulta costaba 7.7 s.

## Alternativas consideradas

- Trigger por fila: medido 46 % más lento en carga masiva (249 µs contra 134 µs por fila).

## Decisión

T2 es un trigger por sentencia que valida todo el lote con un único JOIN sobre la tabla de transición; si una fila es inválida se revierte la sentencia completa.

## Consecuencias

- Misma garantía de integridad con menor costo.
