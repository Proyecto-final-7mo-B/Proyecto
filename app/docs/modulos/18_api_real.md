# Paso 18 · La app contra la API real

**Estado:** terminado (contra la API de `main` en local) · **Fecha:** 30-nov-2026 · **Contrato:** v1.10 · **IA:** asistido (Claude), revisado por Samuel Rizo

Hasta el Paso 17 la app se construyó con los repositorios *fake*. Este paso comprueba que **los mismos repositorios
`_api` y las mismas pantallas** funcionan contra el backend real de Angel (`main`, con los PRs #63–#75: auth
completa, hábitos v1.9, check-ins, progreso, Escalera, señales, Laboratorio, cápsulas, logros, cuenta y admin).

**Resultado: no hubo que cambiar código de la app.** Las formas del contrato coinciden en todos los endpoints que la
app usa. Los dos desajustes que habrían roto la app contra la API real ya se corrigieron antes, al revisar los PRs
de Angel:
- `GET /progreso` manda `cumplimiento: null` en los días que no han llegado (Paso 15);
- `GET /admin/metricas` manda `null` en usuarios activos, cumplimiento y racha promedio si la analítica no responde
  (Paso 17).

## Dónde se probó y por qué ahí

Contra la API de `main` **levantada en local**, no contra producción:
- **nodo1 todavía corre `2784d17`** (29-nov): no tiene la Escalera, las cápsulas, los logros, las señales, la cuenta
  ni el admin. Hay que desplegar `main` ahí (lo hace Jael con `infraestructura/18_api_nodo1/`).
- La prueba **crea y borra datos** (un hábito, check-ins, una cápsula, una cuenta nueva que luego se elimina,
  suspender y reactivar a un usuario…). Eso no se hace en producción.
- En local, las cuentas de prueba y las llaves son de **desarrollo** (`entorno_local_backend/.env`).

Cómo se levantó:
1. `entorno_local_backend`: `docker compose up -d` (PostgreSQL en el 55432 porque el 5432 lo ocupa el de la laptop) y
   `docker compose run --rm poblar` (45 cuentas de prueba).
2. Los cambios de la base posteriores al entorno: `db/cambios/2026-11-28_deshacer_eliminar_editar.sql` y
   `2026-11-29_fuentes_laboratorio.sql` (los mismos del clúster).
3. La API de `main` con `backend/docker-compose.yml` de Angel (red del entorno), con el `.env` de desarrollo más
   `KAIZEN_MONGO_URL` del MongoDB local y una llave de seudónimo de desarrollo.

## Las dos pruebas

### 1. Contrato, endpoint por endpoint (`test/api/contrato_api_test.dart`, 9 pruebas)

Usa los repositorios `_api` de la app (cliente `dio`, interceptores de zona horaria y de renovación, los modelos y
`problem+json`). Por cada endpoint: que responda, que el JSON se lea con el modelo de la app y que los errores lleguen
con su `type`.

| Grupo | Qué se prueba |
|---|---|
| Auth | 401 credenciales, 403 cuenta suspendida, renovar, salir (y el token ya no sirve) |
| Catálogo | 5 categorías, 22 subcategorías con referencias, 58 fuentes |
| Hábitos | Listar, detalle, protegidos, 100 recomendados, crear desde una recomendación (y el 409 KZ019 al cambiar su unidad), crear personalizado, editar meta y frecuencia, Escalera del hábito, eliminar (y luego 404) |
| Check-ins | Registrar, reenviar (idempotente), deshacer, lote con un deshacer, historial |
| Progreso | Semana, mes y año |
| Escalera | Las sugerencias pendientes de Lucía; responder "Mantener" y el 409 al responder de nuevo |
| Señales, Laboratorio, cápsulas, logros | Guardar y listar señales; perspectivas (o 503 sin ETL); crear una cápsula de 66 días y el 409 "sellada" al abrirla; 10 logros |
| Cuenta (ARCO) | Ver, nombre, exportar; con una cuenta nueva: registro, retirar consentimiento, contraseña (401 con la actual mal), recuperar, restablecer con un enlace que no existe (400), eliminar y ya no poder entrar |
| Admin | 403 a un usuario normal; usuarios enmascarados y búsqueda exacta; métricas; catálogo; suspender (422 sin motivo) y reactivar; subcategoría; crear categoría (409 si se repite) y desactivarla; analítica y clúster (o 503) |

### 2. La app real en modo API (`integration_test/api_real_test.dart`, 2 pruebas en Linux)

Abre la app de escritorio con `Dependencias.api` contra la API local:
- **Daniela:** entra y recorre Hoy, Hábitos, Progreso, Mi semana, Escalera, Laboratorio, Cápsulas, Logros, Acerca de,
  Perfil, Privacidad y Nuevo hábito. Ninguna muestra un error.
- **Admin:** el panel carga sin error; los indicadores muestran "La analítica no está disponible ahora", porque en
  local no corre el ETL (es lo esperado, no una falla).

## Resultado (30-nov-2026, sobre la base recién poblada)

- `contrato_api_test`: **9 de 9** en verde.
- `api_real_test`: **2 de 2** en verde.
- **134 peticiones** a la API en 56 combinaciones de endpoint y código; las de error (401, 403, 404, 409, 422, 503)
  son las provocadas a propósito.
- Evidencia: `Evidencias_generales/frontend/18_api_real/` (`contrato_api_test.txt`, `api_real_integracion.txt`,
  `peticiones_api.txt`).

**Lo que no se pudo probar en local:**
- `GET /admin/analitica` con datos: hace falta que el ETL corra (en producción corre cada 3 h en el HomeLab).
- `GET /admin/cluster`: Angel aún no lo programa (responde 503 y el panel oculta la tarjeta, como dice el contrato).

## Cómo correrlas

No corren con `flutter test` normal (la etiqueta `api` y la falta de `KAIZEN_API_URL` las omiten).

```bash
# Con el entorno local y la API levantados (ver arriba):
cd app
export KAIZEN_API_URL=http://127.0.0.1:8000/api/v1
export KAIZEN_API_CONTRASENA='…'      # KAIZEN_DEMO_PASSWORD de entorno_local_backend/.env (de desarrollo)
flutter test --tags api test/api
flutter test integration_test/api_real_test.dart -d linux \
  --dart-define=KAIZEN_API_URL=$KAIZEN_API_URL --dart-define=KAIZEN_API_CONTRASENA=$KAIZEN_API_CONTRASENA
```

La prueba de la Escalera necesita una base recién poblada (si la sugerencia de Lucía ya se respondió, se marca como
omitida). **Nunca contra producción**: crea y borra datos.

Para usar la app a mano contra la API local:
`flutter run -d linux --dart-define=KAIZEN_FUENTE=api --dart-define=API_BASE_URL=http://127.0.0.1:8000/api/v1`.
Sin `API_BASE_URL`, la app en modo API usa producción (`https://proyecto-kaizen…/api/v1`).

## Lo que sigue

1. **Desplegar `main` en nodo1** (Jael): con eso, la app en modo API funciona completa contra producción.
2. Paso 19: compilaciones (APK firmado contra producción, Linux, Windows) y volver a publicar la web desde `main`.
3. Paso 20: pruebas funcionales con evidencia en las 3 plataformas.

## Archivos

| Archivo | Qué |
|---|---|
| `test/api/contrato_api_test.dart` | Las 9 pruebas de contrato |
| `integration_test/api_real_test.dart` | La app real en modo API |
| `dart_test.yaml` | La etiqueta `api` |
