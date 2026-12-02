# Decisión 006: Invariantes en la base, orquestación en la API

- **Estado:** Vigente · 2.ª entrega
- **Responsable:** Jael Dantez Contreras Estrada

## Contexto

Varias reglas, si se violan, corrompen datos sin importar qué cliente escriba (API, ETL, administración).

## Alternativas consideradas

- Todo en la API: un cliente con otra ruta de escritura (ETL, administración) podría romper las reglas.

## Decisión

En la base: unicidad global, coherencia de rachas, inmutabilidad de cápsulas y bitácora, consentimiento. En la API: lo que necesita secretos o servicios externos (Argon2, AES, JWT), la orquestación HTTP y la política de producto que cambia seguido. La Escalera corre en SQL por conjuntos (3 s para 2,543 hábitos) con prueba de paridad en Python.

## Consecuencias

- Las cuentas de servicio escriben mediante procedimientos (P1-P9).
