# Registro de decisiones de diseño

Cada decisión importante (fragmentación, postura CAP, distribución de nodos, controles de seguridad, arquitectura de la
app) o desviación de lo entregado se registra aquí con su contexto, las alternativas consideradas, la decisión y sus
consecuencias. Una decisión no se borra: si cambia, se escribe una nueva y la anterior pasa a "Reemplazada por Decisión NNN".
001–012 vienen de la primera y la segunda entrega; 013 en adelante, de la puesta en marcha.

| N.º | Decisión | Área | Estado |
|---|---|---|---|
| [001](001-shard-key.md) | Shard key `usuario.region` (3 valores) | db | Vigente |
| [002](002-un-cluster-patroni.md) | Un clúster Patroni + particionamiento declarativo | db | Vigente |
| [003](003-postura-cp.md) | CP con `synchronous_mode_strict` | db | Vigente, verificada |
| [004](004-nube-nativa-homelab-contenedores.md) | Nativo en la nube; contenedores en el HomeLab | infra | Vigente |
| [005](005-bitacora-por-mes.md) | Bitácora particionada por mes y sin FK | db | Vigente |
| [006](006-invariantes-en-la-base.md) | Invariantes en la base, orquestación en la API | db | Vigente |
| [007](007-rls.md) | RLS como segunda barrera anti-IDOR | db | Vigente |
| [008](008-db-api-psycopg-sin-orm.md) | DB-API 2.0 con psycopg 3, sin ORM | backend | Por revisar (Jesús Ángel) |
| [009](009-arquitectura-hexagonal.md) | Arquitectura hexagonal en el backend | backend | Por revisar (Jesús Ángel) |
| [010](010-firewall-nsg-ufw.md) | Firewall NSG + ufw | infra | Vigente |
| [011](011-trigger-por-lote.md) | Validación de check-ins por sentencia | db | Vigente |
| [012](012-jwt-eddsa.md) | JWT firmado con EdDSA (Ed25519) y renovación rotativa | backend | Por revisar (Jesús Ángel) |
| [013](013-pymongo-4-10.md) | Mantener pymongo 4.10.1 aunque pip-audit reporte avisos | backend | Vigente |
| [014](014-plan-b-replica-en-caliente.md) | Plan B como réplica en caliente | infra | Vigente |
| [015](015-ca-interna-fuera-de-linea.md) | CA interna fuera de línea | infra | Vigente |
| [016](016-respaldos-pgbackrest.md) | Respaldos pgBackRest cifrados, SFTP y firmados | infra | Vigente |
| [017](017-watchdog-patroni.md) | Watchdog de Patroni | infra | Vigente |
| [018](018-ids-y-bitacoras.md) | Suricata en nodo1 y bitácoras centralizadas | infra | Vigente |
| [019](019-mongodb-4-4.md) | MongoDB 4.4 en el HomeLab (CPU sin AVX) | infra | Vigente |
| [020](020-respaldo-cientifico-en-la-base.md) | Rangos con respaldo científico en la base de datos | db | Vigente |
| [021](021-capsulas-7-30-66-y-protector.md) | Cápsulas de 7, 30 y 66 días y protector de racha | db | Vigente |
| [022](022-mvvm-y-repositorios-fake.md) | MVVM con repositorios intercambiables en la app | app | Vigente |
| [023](023-drift-y-cola-sin-conexion.md) | Base local con drift y cola sin conexión | app | Vigente |
| [024](024-desmarcar-es-borrar.md) | Desmarcar borra el check-in; eliminar reemplaza a archivar | db, app | Vigente |
| [025](025-etl-homelab-seudonimo.md) | ETL en el HomeLab con seudónimo y k ≥ 5 | datos | Vigente |
| [026](026-graficas-matplotlib-en-servidor.md) | Gráficas de los indicadores con Matplotlib en el servidor | datos, app | Vigente |
| [027](027-web-mismo-dominio.md) | App web en el mismo dominio que la API | infra, app | Vigente |
| [028](028-foto-de-capsula-en-el-telefono.md) | La foto de la cápsula se queda en el teléfono | app | Vigente |
| [029](029-tareas-programadas-systemd.md) | Tareas programadas con systemd y un rol propio | infra | Vigente |
| [030](030-avisos-locales-sin-push.md) | Avisos locales adaptativos, sin push del servidor | app | Vigente |
| [031](031-politica-de-contrasenas.md) | Contraseñas de 18 a 128 caracteres sin reglas de composición | backend | Vigente |

La decisión de MongoDB 4.4 se numeró 013 en la segunda entrega; al restaurarlo pasó a 019, porque el 013 ya era el de
pymongo.
