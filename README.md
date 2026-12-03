# Kaizen

Aplicación multiplataforma para formar hábitos con base en evidencia científica. El usuario elige uno de 100 hábitos
recomendados (o crea uno propio), marca su cumplimiento cada día y ve sus rachas y su progreso; cada meta se compara con
lo que recomienda la evidencia (OMS, AASM, EFSA…). Tres funciones la distinguen:

- **Escalera Kaizen:** ajusta la meta según el desempeño real (sube un micro-paso con ≥ 85 % de cumplimiento en 14 días;
  propone bajar con < 50 %).
- **Laboratorio personal:** con consentimiento, relaciona hábitos con ánimo y energía ("asociaciones, no causas").
- **Cápsula Kaizen:** un mensaje cifrado para el yo futuro que se abre al llegar a una racha de 7, 30 o 66 días.

Además: protector de racha (un día fallado por semana no la rompe), 10 logros, avisos locales, funcionamiento sin
conexión y un panel de administración con 8 indicadores.

Proyecto Integrador de 7.º semestre (Ingeniería de Datos I, Programación Python, Programación de Dispositivos Móviles y
Seguridad en Sistemas de Cómputo I).

| | |
|---|---|
| App web | https://proyecto-kaizen.northcentralus.cloudapp.azure.com/ |
| API (salud) | https://proyecto-kaizen.northcentralus.cloudapp.azure.com/api/v1/salud |
| Decisiones de diseño | [`docs/decisiones/`](docs/decisiones/) |

## Integrantes y responsabilidades

| Integrante | Usuario de GitHub | Componente principal | Carpetas |
|---|---|---|---|
| Jael Dantez Contreras Estrada | `https-Contreras` | Infraestructura, base de datos distribuida, ETL de analítica y coordinación | `infraestructura/`, `db/`, `backend/src/kaizen/etl/` |
| Jesús Ángel Vázquez Sánchez | `AngelVaz12` | API REST en Python y seguridad de la aplicación | `backend/` |
| Samuel Ignacio Rizo González | `NeishotRizo` | Aplicación Flutter | `app/` |

Cada cambio entra a `main` (protegida) por un pull request ligado a su issue y revisado por otro integrante. El uso de
IA se declara en el mensaje de cada commit asistido ("IA: asistido (Claude). Revisado por …") y en la bitácora de IA.

## Arquitectura

```
 App Flutter (Android · Linux · Windows · Web)
        │  HTTPS (TLS 1.2/1.3) · JWT EdDSA · JSON
        ▼
 Nginx + Let's Encrypt (nodo1) ── la app web en "/" y la API en "/api/v1"
        │
        ▼
 API FastAPI (nodo1) ──▶ PostgreSQL 16 + Patroni + etcd: 3 nodos en Azure, réplica síncrona estricta (CP),
        │                fragmentado por región (MX-NORTE, MX-CENTRO-SUR, LATAM), seguridad por fila
        └─────────────▶ MongoDB 4.4 de analítica (HomeLab)
 Tareas programadas (nodo1, systemd): Escalera diaria, limpieza, logros, verificación de rachas, particiones
 ETL (HomeLab, cada 3 h): réplica de PostgreSQL → pandas → seudónimo HMAC → MongoDB → indicadores y gráficas (Matplotlib)
 Todos los equipos (3 VMs, HomeLab y laptop de administración) se comunican por WireGuard.
```

Cómo está desplegada cada pieza (red, firewall, certificados, clúster, respaldos, IDS, monitoreo, API, web y ETL):
[`infraestructura/`](infraestructura/README.md), un documento por tecnología.

## Tecnologías

| Capa | Tecnología |
|---|---|
| App | Flutter 3.47 / Dart 3.13, Material 3, MVVM (provider, go_router), dio, drift (SQLite y WebAssembly), flutter_secure_storage, image_picker, permission_handler, flutter_local_notifications, fl_chart |
| Backend | Python 3.12, FastAPI, Pydantic, psycopg 3 (DB-API 2.0), pymongo, pandas, Matplotlib, Argon2id, AES-256-GCM, JWT EdDSA |
| Base transaccional | PostgreSQL 16 + Patroni + etcd (3 nodos), particionamiento por lista, RLS, pgBackRest |
| Base analítica | MongoDB 4.4 |
| Infraestructura | Azure (3 VMs Ubuntu 24.04), HomeLab Fedora con Podman, WireGuard, NSG + ufw + firewalld, Nginx, Suricata, Fail2ban, AIDE, auditd, Prometheus y Grafana |
| Calidad | GitHub Actions en cada cambio: ruff, mypy, bandit, pip-audit, gitleaks, pytest (cobertura ≥ 60 %) y las pruebas SQL. En la app: `flutter analyze`, pruebas unitarias, de widgets, *goldens* y de integración |

## Estructura del repositorio

```
app/              Aplicación Flutter (una base de código para Android, Linux, Windows, web, iOS y macOS)
backend/          API REST, ETL, reportes con Matplotlib y tareas programadas (arquitectura hexagonal)
db/               Esquema de PostgreSQL, cambios fechados con su reversión, pruebas SQL y generador de datos sintéticos
docs/             OpenAPI de la API y registro de decisiones de diseño
infraestructura/  Cómo está desplegado cada servicio, sin secretos
.github/          Integración continua
```

## Requisitos

| Para | Necesitas |
|---|---|
| Base de datos | PostgreSQL 16 (las pruebas SQL también corren en 18) |
| Backend | Python 3.12 o Docker |
| App | Flutter ≥ 3.47 (Dart ≥ 3.13); para Android, el SDK de Android; para Linux, `clang`, `cmake`, `ninja-build`, `libgtk-3-dev` y `libsecret-1-dev`; para Windows, Visual Studio con "Desarrollo para el escritorio con C++" |
| Analítica (opcional) | MongoDB 4.4 o superior |

Ningún secreto vive en el repositorio. Las llaves y contraseñas se pasan por variables de entorno `KAIZEN_*` (lista
completa en `backend/src/kaizen/config.py`); en producción están en archivos con permisos 600 fuera del código.

## Instalación y ejecución en local

### 1. Base de datos

```bash
psql -U postgres -c "CREATE ROLE kaizen_owner LOGIN"   # dueño del esquema (solo la primera vez)
cd db/cambios
PGHOST=localhost ./run_pruebas.sh   # recrea la base kaizen, aplica sql/01-07 y todos los cambios, y corre las 272 pruebas
```

La estructura vigente es `db/sql/01`–`07` más los scripts de `db/cambios/` en orden de fecha. Para datos de prueba,
`db/sql/91_carga_demo.sql` (pocos) o el generador de `db/sinteticos/` (~100 mil check-ins). Detalle en
[`db/README.md`](db/README.md).

### 2. API

```bash
cd backend
python3.12 -m venv .venv && source .venv/bin/activate
pip install --require-hashes -r requirements/dev.txt && pip install --no-deps -e .
# Variables mínimas (valores de desarrollo): KAIZEN_DB_CONNINFO, KAIZEN_DB_PASSWORD, KAIZEN_EMAIL_HMAC_KEY,
# KAIZEN_CAPSULA_KEY_V1, KAIZEN_JWT_LLAVE_PRIVADA, KAIZEN_JWT_KID (en un archivo .env, que no se sube)
uvicorn kaizen.api.main:crear_app --factory --reload
```

Prueba: http://localhost:8000/api/v1/salud y la documentación interactiva en http://localhost:8000/docs. También se
puede levantar con `docker compose up --build` (ver [`backend/README.md`](backend/README.md)).

### 3. App

```bash
cd app
flutter pub get
flutter run -d linux --dart-define=KAIZEN_FUENTE=fake                      # sin servidor, con datos de demostración
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:8000/api/v1   # contra la API local
```

Por omisión la app usa la API de producción. Compilaciones de entrega:

```bash
flutter build apk --release          # Android (firmado con la llave del proyecto)
flutter build linux --release        # ejecutable nativo en build/linux/x64/release/bundle/
flutter build windows --release      # ejecutable nativo en build\windows\x64\runner\Release\
flutter build web --release          # se publica en nodo1 (infraestructura/19_web_nodo1/)
```

### 4. Pruebas

```bash
cd backend && ruff check . && mypy src && pytest              # unitarias y de API, con cobertura
cd app && flutter analyze && flutter test                      # unitarias, de widgets y goldens
cd app && flutter test integration_test/<flujo>_test.dart -d linux   # integración (una a la vez)
```

## Seguridad y privacidad

- Solo los puertos 80 y 443 de nodo1 están abiertos a Internet; todo lo demás va por WireGuard y firewall con
  denegación por omisión.
- Contraseñas con Argon2id; mensaje de la cápsula con AES-256-GCM; tokens y manifiestos de respaldo firmados con
  Ed25519; TLS en todos los canales (CA interna fuera de línea).
- Seguridad por fila en PostgreSQL, seudónimo HMAC y k ≥ 5 en la analítica, y derechos ARCO desde la app.
- Endurecimiento con Lynis, AIDE, auditd y Fail2ban; IDS con Suricata; bitácoras centralizadas.
- El sistema solo contiene datos sintéticos.
