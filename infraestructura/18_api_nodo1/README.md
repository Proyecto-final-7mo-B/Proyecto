# API de Kaizen en nodo1

## Qué hace
Corre la API (FastAPI) que usa la app. Nginx la publica por HTTPS en `/api/` y la API se conecta al clúster de
PostgreSQL (al nodo que sea primario) con el rol `kaizen_api`. Desplegada el 28-nov-2026 con el commit `211c44d` de
`main` (hasta el PR #57: check-ins).

```
App ──HTTPS 443──▶ Nginx (nodo1, límites por zona) ──▶ uvicorn 127.0.0.1:8000 (2 procesos, usuario kaizen)
                                                          │  kaizen_api, TLS verify-full, target_session_attrs=read-write
                                                          ▼
                                       PostgreSQL: 10.10.0.1, 10.10.0.2, 10.10.0.3 (libpq elige el primario)
```

## Cómo está desplegado

| Pieza | Dónde (nodo1) | En este repositorio |
|---|---|---|
| Código | `/opt/kaizen/api/releases/<commit>/` (root, solo lectura); `actual` apunta a la versión activa | `backend/` |
| Entorno virtual | `/opt/kaizen/api/releases/<commit>/venv` (Python 3.12.3, dependencias con hash de `requirements/base.txt`); `venv` apunta al activo | — |
| Versión activa | `/opt/kaizen/api/VERSION` (commit y fecha) | — |
| Servicio | `/etc/systemd/system/kaizen-api.service` (habilitado: arranca con nodo1) | [`kaizen-api.service`](kaizen-api.service) |
| Instalador | Se copia a `/tmp` y se corre con sudo | [`instalar.sh`](instalar.sh) |
| Configuración y secretos | `/etc/kaizen/api.env` (root 600; lo lee systemd, no el proceso) | — (nunca) |
| CA interna | `/etc/kaizen/ca.crt` (644; la carpeta `/etc/kaizen` es `root:kaizen 750`) | — |
| Usuario | `kaizen` (de sistema, sin login, sin carpeta personal real) | — |
| Proxy | `/etc/nginx/sites-available/kaizen` (ya existía: `/api/` → `127.0.0.1:8000`) | [`08_nginx_https`](../08_nginx_https/) |

**Variables de `api.env`:** `KAIZEN_DB_CONNINFO` (agregada el 28-nov; la cadena con los 3 nodos, sin contraseña),
`KAIZEN_DB_PASSWORD`, `KAIZEN_JWT_LLAVE_PRIVADA`, `KAIZEN_JWT_KID`, `KAIZEN_EMAIL_HMAC_KEY`, `KAIZEN_CAPSULA_KEY_V1`,
`KAIZEN_URL_RESTABLECER`, `KAIZEN_MONGO_API_PASSWORD` y `KAIZEN_ANALITICA_HMAC_KEY`. Copias anteriores:
`api.env.antes-analitica-20261126` y `api.env.antes-api-20261128`.

**Endurecimiento del servicio:** sin privilegios ni capacidades (`NoNewPrivileges`, `CapabilityBoundingSet=` vacío),
sistema de archivos de solo lectura (`ProtectSystem=strict`), sin `/home`, `/tmp` privado, sin dispositivos, kernel y
cgroups protegidos, solo sockets IP y Unix, `UMask=0077`, 1 GB de memoria y 128 tareas como máximo. Escucha solo en
`127.0.0.1`: el firewall no cambia.

**Conexiones:** 2 procesos × 10 conexiones = 20 como máximo (el rol `kaizen_api` admite 40).

## Operación

```bash
systemctl status kaizen-api
journalctl -u kaizen-api -n 50                    # arranque y errores (sin bitácora de accesos: la lleva Nginx)
curl -s http://127.0.0.1:8000/api/v1/salud        # {"estado":"ok","base_de_datos":"ok"}
cat /opt/kaizen/api/VERSION
sudo systemctl restart kaizen-api
```

**Actualizar a otro commit** (desde la laptop, en `repositorio_git/`):

```bash
C=$(git rev-parse --short origin/main)
git archive --format=tar.gz -o /tmp/kaizen-backend-$C.tar.gz $C backend
scp /tmp/kaizen-backend-$C.tar.gz infraestructura/18_api_nodo1/instalar.sh nodo1-proyecto:/tmp/
ssh nodo1-proyecto "sudo bash /tmp/instalar.sh /tmp/kaizen-backend-$C.tar.gz $C && sudo systemctl restart kaizen-api"
```

**Regresar a la versión anterior:** `sudo ln -sfn /opt/kaizen/api/releases/<commit>/venv /opt/kaizen/api/venv`
(y `actual`) y `sudo systemctl restart kaizen-api`. Cada versión trae su propio entorno virtual.

## Cómo comprobarlo (28-nov-2026)

| Prueba | Resultado |
|---|---|
| `/api/v1/salud` por HTTPS desde fuera | `{"estado":"ok","base_de_datos":"ok"}` |
| Sin token | 401 `token-invalido` con el formato problem+json del contrato |
| Login `demo@kaizen.test` (datos sintéticos del clúster) | 200 en ~0.6 s |
| Categorías, hábitos, recomendados, fuentes | 5 categorías / 22 subcategorías, 4 hábitos con racha, 100 recomendados, 53 fuentes |
| Historial y check-in | 26 check-ins; reenviar uno existente da 200 y no cambia nada; el lote lo acepta |
| Hábito ajeno o inexistente | 404 `no-encontrado` |
| Usuario `kaizen` | Lee la CA, **no** lee `api.env` |
| Reinicio del servicio | Vuelve a "ok" en segundos; ~118 MB de memoria |

## Tareas programadas (desde el 28-nov)

Las 5 tareas del contrato (§6.12) corren con el **mismo paquete** que la API (`python -m kaizen.tareas <tarea>`)
y el rol `kaizen_tareas`, que solo puede ejecutar sus procedimientos y no lee ninguna tabla. Horas en UTC;
`Persistent=true`: si nodo1 estaba apagado a esa hora, la tarea corre al encender.

| Temporizador | Cuándo | Qué llama |
|---|---|---|
| `kaizen-tarea-escalera.timer` | Diario 08:00 | `sp_generar_sugerencias`: micro-pasos de la Escalera v2 |
| `kaizen-tarea-limpieza.timer` | Diario 08:30 | `sp_limpiar_expirados`: sesiones y tokens de recuperación vencidos |
| `kaizen-tarea-logros.timer` | Lunes 08:15 | `sp_otorgar_logros_semanales` |
| `kaizen-tarea-verificar-rachas.timer` | Domingos 09:00 | `sp_reconstruir_rachas`: debe dar 0; si no, la unidad falla para avisar |
| `kaizen-tarea-particiones.timer` | Día 25, 09:30 | `sp_crear_particion_bitacora` de los 2 meses siguientes |

| Pieza | Dónde (nodo1) | En este repositorio |
|---|---|---|
| Servicio (plantilla) | `/etc/systemd/system/kaizen-tarea@.service`: usuario `kaizen`, lee **solo** `/etc/kaizen/tareas.env`, mismo endurecimiento que la API, 256 MB | [`kaizen-tarea@.service`](kaizen-tarea@.service) |
| Temporizadores | `/etc/systemd/system/kaizen-tarea-<tarea>.timer` (habilitados) | `kaizen-tarea-*.timer` |
| Configuración | `/etc/kaizen/tareas.env` (root 600): `KAIZEN_TAREAS_DB_PASSWORD` y `KAIZEN_TAREAS_DB_CONNINFO` (la cadena de la API con `user=kaizen_tareas`) | — |

```bash
systemctl list-timers 'kaizen-tarea-*'
sudo systemctl start kaizen-tarea@escalera.service      # correr una tarea ya
journalctl -u kaizen-tarea@escalera -n 20               # su resultado (una línea JSON)
```

Comprobado el 28-nov-2026 (commit `baba9ac` desplegado con `instalar.sh`; la API siguió en "ok"): las 5 tareas
corrieron una vez a mano con `systemctl start` y terminaron en `success` como `kaizen_tareas`: limpieza 0/0,
escalera 59 sugerencias creadas, logros 0 (ya otorgados), verificar-rachas **0 corregidas** y particiones
2026-12 y 2027-01. Los 5 temporizadores quedaron habilitados. Copia previa de la configuración:
`/etc/kaizen/tareas.env.antes-tareas-20261128`.

## Pendiente

- **AIDE:** regenerar su base después de este despliegue (`sudo aideinit -y -f`), para que la revisión diaria no lo
  reporte como cambio. Lo decide quien administra el servidor.
- **MongoDB** (`KAIZEN_MONGO_URL`) y **correo** (`KAIZEN_SMTP_*`): cuando existan esas partes en el backend.
