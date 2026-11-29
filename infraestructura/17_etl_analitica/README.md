# ETL de analítica (HomeLab)

## Qué hace
Lee una **réplica** de PostgreSQL, limpia los datos, cambia cada usuario por un seudónimo y deja en MongoDB todo lo
que usan el **Laboratorio** (F2) y el **panel de administración** (indicadores I1–I8 y KPIs). Además genera las
gráficas de Matplotlib (PNG) de los 8 indicadores para el reporte técnico.

- **Cuándo:** 5 minutos después de encender el HomeLab y luego **cada 3 horas** (`kaizen-etl.timer`).
- **Código:** `backend/src/kaizen/etl/` y `backend/src/kaizen/reportes/` (`python -m kaizen.etl`).
- **La API no calcula nada:** `GET /admin/analitica` lee un solo documento (`panel_admin`) y
  `GET /laboratorio/perspectivas` lee `perspectivas_semanales` (contrato v1.8).

```
réplica PostgreSQL ──kaizen_etl (solo lectura, TLS)──▶ contenedor kaizen-etl (HomeLab) ──kaizen_etl (TLS)──▶ MongoDB
  registro, habito, racha,                              extraer → limpiar → seudonimizar          resumen_diario
  señales, cápsulas, logros,                            → transformar → cargar → Laboratorio      metricas_globales
  ajustes, referencias…                                 → indicadores → gráficas → cerrar         perspectivas_semanales
                                                                                                  referencias · indicadores
                                                         /var/lib/kaizen-homelab/etl/reportes/    panel_admin · etl_control
                                                         (I1.png … I8.png)
```

## Cómo está desplegado

| Pieza | Dónde (HomeLab) | En este repositorio |
|---|---|---|
| Imagen | `localhost/kaizen-etl:0.3` (Python 3.12.16, dependencias fijadas con hash de `backend/requirements/base.txt`, el paquete `kaizen` instalado) | — |
| Construcción | `/opt/kaizen-homelab/etl/` (`Containerfile`, `base.txt`, `backend/`, `prueba_conexion.py`) | [`Containerfile`](Containerfile) |
| Configuración sin secretos | `/opt/kaizen-homelab/etl/etl.env` | [`etl.env`](etl.env) |
| Secretos (700/400, UID 41004) | `/etc/kaizen-homelab/secretos/etl/`: `kaizen_etl_db_password`, `kaizen_mongo_etl_password`, `kaizen_analitica_hmac_key` | — (nunca) |
| CA | `/etc/kaizen-homelab/tls/etl/ca.crt` | — |
| Lanzador | `/usr/local/sbin/kaizen-etl` | [`kaizen-etl`](kaizen-etl) |
| Servicio y temporizador | `/etc/systemd/system/kaizen-etl.service` y `.timer` | [`kaizen-etl.service`](kaizen-etl.service), [`kaizen-etl.timer`](kaizen-etl.timer) |
| Salidas | `/var/lib/kaizen-homelab/etl/` (UID 41004): `calidad/ultima_corrida.json`, `cuarentena/` (JSON y CSV), `reportes/I1.png … I8.png`, `exportes/` (`panel.json`, `indicadores.csv`, `regiones.csv`) | — |
| Entrada (opcional) | `/var/lib/kaizen-homelab/etl/entrada/`: registros y señales importados (`registros*.csv|json`, `senales*.csv|json`); pasan por la misma limpieza | — |
| Respaldo de la versión 0.1 | `/opt/kaizen-homelab/etl/respaldo_0.1_2026-11-28/` (las imágenes 0.1 y 0.2 se conservan) | — |

**Seguridad del contenedor:** UID 41004 sin privilegios, `--cap-drop ALL`, `no-new-privileges`, sistema de archivos
de solo lectura (solo `/tmp` y las salidas se escriben), 768 MB de memoria (usa ~300 MB), 256 procesos, secretos como
archivo, red del anfitrión (sale por `wg-kaizen` a las réplicas y entra a MongoDB por 127.0.0.1).

**Privacidad:** el rol `kaizen_etl` no puede leer nombre, correo ni el mensaje de la cápsula, y las consultas tampoco
piden el nombre del hábito. En MongoDB cada usuario es `usuario_sdn` = HMAC-SHA256 de su id con
`kaizen_analitica_hmac_key`. Los agregados entre usuarios solo se publican con 5 o más (k-anonimato). Si alguien
cancela su cuenta, la siguiente corrida borra su `resumen_diario` y sus perspectivas.

## Qué hace cada corrida

| Etapa | Qué hace |
|---|---|
| Extraer | 14 consultas en una transacción de solo lectura (`REPEATABLE READ`) a una réplica (`prefer-standby`) |
| Extraer importados | Lee los CSV/JSON de `entrada/` (con `with`) y los junta con lo de la base |
| Limpiar | Duplicados, fechas fuera de rango, `cumplido` inválido, hábito inexistente, señales fuera de 1–5 → cuarentena; valores > 10 × la meta se recortan |
| Transformar | Un renglón por hábito y día con la racha (misma regla y protector que `fn_rachas`), nivel, cápsula, zona de la evidencia y volumen |
| Cargar | Upserts idempotentes en lotes de 2,000 |
| Laboratorio | Perspectivas por usuario y semana (asociación, franja, riesgo, cápsula cercana, rango de la evidencia, hábito formado) |
| Indicadores | I1–I8 y los KPIs del panel → `indicadores` y `panel_admin` |
| Gráficas | 8 PNG con Matplotlib (método plantilla: una clase por tipo de gráfica) |
| Cerrar | `etl_control` (`estado`, duración por etapa, filas, cuarentena, importados) y, con escritura atómica (`EscrituraAtomica`), `calidad/ultima_corrida.json`, la cuarentena y los exportes |

**Completa o incremental:** la primera corrida del día (o la que sigue a una falla) reescribe todo el historial y 13
semanas del Laboratorio; las demás, solo los últimos 3 días y las 2 semanas más recientes. Los indicadores siempre se
recalculan con todo. Con los datos sintéticos (965 usuarios, 100,080 check-ins) la completa tarda ~3 min y la
incremental ~2 min en el HomeLab.

## Operación

```bash
systemctl list-timers kaizen-etl.timer            # próxima corrida
sudo systemctl start kaizen-etl.service           # correrlo ya (queda en el journal y reinicia el conteo de 3 h)
journalctl -u kaizen-etl -n 30                    # salida de la última corrida (duración por etapa)
sudo cat /var/lib/kaizen-homelab/etl/calidad/ultima_corrida.json
sudo ls /var/lib/kaizen-homelab/etl/reportes/     # gráficas PNG del reporte
sudo kaizen-etl /app/prueba_conexion.py           # solo la prueba de conexión (no escribe nada)
```

Para copiar las gráficas a la laptop:
`ssh fedora-server 'sudo tar -C /var/lib/kaizen-homelab/etl -cz reportes' | tar -xz`.

## Actualizar el código

1. Copiar `backend/` del repositorio a `/opt/kaizen-homelab/etl/backend/` (dueño root, 644/755, `restorecon -R`).
2. `sudo podman build -t localhost/kaizen-etl:<versión> /opt/kaizen-homelab/etl` (~2 min en el HomeLab).
3. Cambiar `IMAGEN=` en `/usr/local/sbin/kaizen-etl` y correr `sudo systemctl start kaizen-etl.service`.

## Cómo comprobarlo (28-nov-2026)

| Prueba | Resultado |
|---|---|
| Corrida completa desde systemd | `success` en 185 s: 79,415 `resumen_diario`, 362 `metricas_globales`, 18 `referencias`, 7,475 `perspectivas_semanales`, 8 `indicadores`, 1 `panel_admin` |
| Corrida incremental | `success` en 114 s: 3,856 resúmenes y 1,150 perspectivas actualizados |
| `etl_control` | `estado: ok`, `completa`, duración por etapa |
| Gráficas | `reportes/I1.png` … `I8.png` |
| Prueba de conexión (`prueba_conexion.py`) | TODO OK con la imagen 0.2 |
| Temporizador | Siguiente corrida 3 h después de la última; `OnBootSec=5min` al encender |
| Pruebas del código (`backend/tests/unit/etl/`) | 30 en verde: CSV/JSON con administradores de contexto (escritura atómica, importados sucios, exportes), reglas de limpieza, racha por día = `CalculadoraRacha` (hypothesis), verdad conocida del Laboratorio, k ≥ 5, sin datos personales, idempotencia, cancelación de cuentas, fallas y gráficas |
