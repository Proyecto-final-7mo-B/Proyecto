# Decisión 009: Arquitectura hexagonal en el backend

- **Estado:** Por revisar · 2.ª entrega
- **Responsable:** Jesús Ángel Vázquez Sánchez

## Contexto

El mismo dominio (frecuencias, rachas con protector, reglas de la Escalera) lo usan la API, el ETL, los reportes y las tareas programadas. Se quería probarlo sin bases de datos.

## Alternativas consideradas

- Capas clásicas acopladas a FastAPI: el ETL y las tareas tendrían que depender del framework web.

## Decisión

Puertos y adaptadores: `dominio` (Python puro y excepciones), `aplicacion` (casos de uso y puertos como `Protocol`), `infraestructura` (PostgreSQL, MongoDB, criptografía, correo) y, como entradas, `api`, `etl`, `reportes` y `tareas`.

## Consecuencias

- Inversión de dependencias: el dominio no importa nada de infraestructura.
- Las pruebas unitarias usan dobles de los puertos; las de integración, las bases reales.
