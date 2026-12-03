# Decisión 016: Respaldos pgBackRest cifrados en el origen, por SFTP y firmados

- **Estado:** Vigente · 22-nov-2026
- **Responsable:** Jael Dantez Contreras Estrada

## Contexto

Hacen falta respaldos fuera de la nube (3-2-1) con RPO bajo, sin que el HomeLab, que está en una casa, pueda leer los datos.

## Alternativas consideradas

- `pg_dump` diario: sin recuperación a un punto en el tiempo y con RPO de 24 h.
- Repositorio en almacenamiento de Azure: depende de la misma nube que se quiere respaldar.
- Cifrar solo en el HomeLab (LUKS): el HomeLab podría leer los datos.

## Decisión

pgBackRest en los tres nodos con repositorio SFTP en el HomeLab (usuario encerrado, solo SFTP, llaves limitadas por IP). AES-256-CBC en el origen (la contraseña no está en el HomeLab). WAL continuo (`archive_timeout` 60 s) asíncrono con cola máxima de 2 GiB. Completo semanal, diferencial diario; solo actúa el primario. El HomeLab firma con Ed25519 cada manifiesto y la restauración verifica la firma antes de empezar.

## Consecuencias

- Restauración probada en 11 s (22-nov-2026).
- Si se pierde la contraseña de cifrado, los respaldos son irrecuperables: hay copia fuera de línea.
