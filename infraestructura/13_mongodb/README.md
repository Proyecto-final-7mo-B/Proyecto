# MongoDB (base analítica)

## Qué hace
Guarda los resúmenes que calcula el proceso ETL a partir de PostgreSQL. De ahí salen el Laboratorio personal (F2) y
los indicadores I1-I8 del panel de administración. **No guarda datos personales:** cada usuario aparece con un
seudónimo `usuario_sdn` (HMAC de su id), sin nombre, correo ni IP.

## Cómo está desplegado

| | |
|---|---|
| Dónde | HomeLab, contenedor `kaizen-mongodb` |
| Versión | MongoDB **4.4.30**. Las versiones 5.0+ exigen un CPU con AVX y el del HomeLab no lo tiene |
| Escucha | 127.0.0.1 y 10.10.0.10, puerto 27017 |
| Acceso por red | Solo desde nodo1 (la API), por regla de firewalld en la zona `kaizen` |
| Cifrado | **TLS obligatorio** con el certificado `homelab` de la CA interna; el cliente verifica con `ca.crt` |
| Autenticación | Usuario y contraseña (SCRAM) |
| Proceso | UID 41000, sin privilegios; límite de 600 MB de RAM (caché de WiredTiger de 0.25 GB) |
| Datos | `/var/lib/kaizen-homelab/mongo` (volumen con etiqueta SELinux) |
| TLS dentro del contenedor | `/etc/kaizen-tls/` (montado de `/etc/kaizen-homelab/tls/mongo/`); TLS 1.0 y 1.1 deshabilitados |

## Base `kaizen_analitica`

| Colección | Contenido | Índice único |
|---|---|---|
| `resumen_diario` | Un documento por usuario y día: cumplimiento, hábitos (categoría, nivel, racha, hora) y señales | `(usuario_sdn, fecha)` |
| `perspectivas_semanales` | Resultado del Laboratorio por usuario y semana ISO | `(usuario_sdn, semana)` |
| `metricas_globales` | Agregados por región y día | `(fecha, region)` |
| `referencias` | Copia del catálogo científico (`referencia_cientifica`) | `_id` = clave de la subcategoría |
| `indicadores` | Los 8 indicadores I1–I8 listos para el panel (la API no puede leer datos de todos por la RLS) | `_id` = `I1`…`I8` |
| `panel_admin` | **Todo** lo que devuelve `GET /admin/analitica` (resumen, I1–I8 y estado del ETL) en un solo documento (v1.8) | `_id` = `actual` |
| `etl_control` | Estado de la última corrida del ETL | `_id` = `marca` |

Desde el 28-nov-2026 la llena el ETL del HomeLab **al encender y cada 3 horas** (ver
[17_etl_analitica](../17_etl_analitica/)). Primera corrida: 79,415 resúmenes diarios, 7,475 perspectivas semanales,
362 métricas, 18 referencias y los 8 indicadores. El detalle de cada documento está en el documento del backend
"MongoDB analítica y ETL" y en el contrato v1.8.

## Cambios del 27-nov-2026 (respaldo científico)

Script idempotente `02-evidencia-cientifica.js` (en el HomeLab: `/opt/kaizen-homelab/config/mongo/`, la carpeta de
inicialización del contenedor, así que en una base nueva corre después de `01-usuarios.js`). En la base existente se
aplicó a mano, autenticando como `admin` con la contraseña leída dentro del contenedor:

```bash
sudo podman exec kaizen-mongodb mongo --quiet --tls --tlsCAFile /etc/kaizen-tls/ca.crt --host 127.0.0.1 \
     --eval 'db.getSiblingDB("admin").auth("admin", cat("/run/secretos/mongo_root.pass").trim())' \
     /docker-entrypoint-initdb.d/02-evidencia-cientifica.js
```

| Qué | Para qué |
|---|---|
| Colección `referencias` (con validador: periodo, confianza y fuentes `F##`) | Copia de `referencia_cientifica` que carga el ETL; los reportes y el Laboratorio citan la fuente |
| Colecciones `indicadores` y `etl_control` | Antes las creaba el ETL; se dejan listas para que la API no falle si el ETL aún no corrió |
| Índices `habitos.subcategoria_clave`, `habitos.zona_evidencia` y `region` en `resumen_diario`; `perspectivas.tipo` en `perspectivas_semanales` | Indicador I7 (hábitos por zona de la evidencia) y perspectivas nuevas (`rango_evidencia`, `habito_formado`) |

Comprobado el 27-nov-2026: la prueba de conexión del contenedor `kaizen-etl` ve, como `kaizen_etl` y desde una réplica,
las 22 subcategorías, las 18 referencias, la zona de cada hábito y los logros, y MongoDB tiene las 6 colecciones.

## Por qué no está replicada
Los requisitos piden replicación solo de la base relacional, y PostgreSQL ya la tiene (3 nodos, failover, plan B y
respaldos). MongoDB guarda **datos derivados**: si se pierden, una corrida del ETL los recalcula desde PostgreSQL. Con el
HomeLab apagado la app sigue funcionando; solo el Laboratorio y los indicadores responden "analítica no disponible".

## Usuarios

| Usuario | Permiso | Quién lo usa | Dónde vive la contraseña |
|---|---|---|---|
| `admin` | Administrador | Solo para administrar | HomeLab `/etc/kaizen-homelab/secretos/mongo/` |
| `kaizen_etl` | Lectura y escritura en `kaizen_analitica` | El ETL | HomeLab `/etc/kaizen-homelab/secretos/` |
| `kaizen_api` | **Solo lectura** en `kaizen_analitica` | La API (desde nodo1) | HomeLab y nodo1 `/etc/kaizen/api.env` (`KAIZEN_MONGO_API_PASSWORD`) |

## Cómo comprobarlo

```bash
sudo podman exec -it kaizen-mongodb mongo --tls --tlsCAFile /etc/kaizen-tls/ca.crt --host 127.0.0.1 \
     -u admin -p --authenticationDatabase admin
> use kaizen_analitica
> db.getCollectionNames()
```

Comprobado desde nodo1 (23-nov-2026): la API conecta con TLS verificado contra la CA, ve las 3 colecciones y una
escritura es rechazada (solo lectura).
