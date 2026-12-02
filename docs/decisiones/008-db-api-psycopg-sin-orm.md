# Decisión 008: DB-API 2.0 con psycopg 3, sin ORM

- **Estado:** Por revisar · 2.ª entrega
- **Responsable:** Jesús Ángel Vázquez Sánchez

## Contexto

Los lineamientos piden conectarse a la base con el estándar DB-API 2.0 y manejar transacciones. Casi todas las escrituras pasan por procedimientos almacenados y la seguridad por fila exige fijar `kaizen.usuario_id` en cada transacción.

## Alternativas consideradas

- SQLAlchemy ORM: agrega una capa que oculta el SQL y no aporta cuando la lógica vive en procedimientos.
- asyncpg: no implementa DB-API 2.0.

## Decisión

psycopg 3 sin ORM. Una *unidad de trabajo* abre la transacción, fija el usuario y la zona horaria con `set_config(…, true)`, confirma o revierte, y traduce los códigos KZ0xx de la base a excepciones del dominio. Las consultas siempre van parametrizadas (`%s`). La cadena de conexión es multi-host con `target_session_attrs=read-write` para encontrar al primario tras un failover.

## Consecuencias

- El SQL queda a la vista y se prueba igual en local que en el clúster.
- Nunca se arma SQL concatenando texto: es la defensa principal contra la inyección.
