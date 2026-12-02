# Decisión 020: Rangos con respaldo científico en la base de datos

- **Estado:** Vigente · 27-nov-2026
- **Responsable:** Jael Dantez Contreras Estrada

## Contexto

El 26-nov decidimos que la app se sustente en evidencia científica: metas con rangos y topes por subcategoría (por ejemplo, no recomendar más ejercicio del máximo).

## Alternativas consideradas

- Reglas solo en la app: cada cliente podría evaluar distinto y el ETL no las vería.

## Decisión

Catálogo jerárquico (5 categorías, 22 subcategorías), `referencia_cientifica` con el rango de cada subcategoría, `fn_evaluar_meta` (zonas baja, óptima, alta y excesiva), Escalera v2 que no sube más allá del óptimo ni baja del piso (sueño 7 h, agua 1.5 L) y 58 fuentes en `fuente_cientifica`. Finanzas no tiene rango.

## Consecuencias

- La app, la API y el ETL usan la misma regla.
- Cada decisión tiene su porqué y su fuente en la investigación del proyecto.
