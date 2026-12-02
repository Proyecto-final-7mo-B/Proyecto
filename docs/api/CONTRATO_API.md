# Kaizen · Contrato de la API v1 (frontend ↔ backend)

- **Versión:** 1.11 · 30-nov-2026. Reemplaza a la tabla de endpoints de la 2.ª entrega (§16.1).
- **Cambio de la 1.11 respecto a la 1.10:** `GET /admin/analitica/graficas/{codigo}` (§6.10): la gráfica de Matplotlib de un indicador como PNG, para que la app muestre las mismas gráficas del reporte técnico. Nada más cambia.
- **Cambio de la 1.10 respecto a la 1.9:** forma de la respuesta de `GET /admin/cluster` (§6.10). El certificado de cliente de Patroni ya está en nodo1 (`Para_Angel_2026-11-29_admin_cluster.md`). Nada más cambia.
- **Cambios de la 1.9 respecto a la 1.8** (pruebas de Jael con la app contra nodo1, 28-nov; la base ya está en el clúster: `db/cambios/2026-11-28_deshacer_eliminar_editar.sql`):
  1. **Deshacer un check-in:** `DELETE /habitos/{habito_id}/registros/{id}` y, en la cola sin conexión, elementos `"deshacer": true` en `POST /registros/lote`. Desmarcar en la app mandaba `cumplido: false`, que la base cuenta como "no lo cumplí" y gastaba el protector o rompía la racha. Deshacer **borra** el check-in: el día vuelve a estar pendiente (§6.5).
  2. **Eliminar un hábito:** `DELETE /habitos/{id}` (204). Reemplaza a "archivar" en la app: borra sus check-ins, racha, niveles, sugerencias y cápsulas; los logros ganados se quedan (§6.4).
  3. **Editar un hábito:** `PATCH /habitos/{id}` acepta ahora `meta` y `frecuencia`. En los hábitos **recomendados** no cambian `subcategoria_id` ni `unidad` (409 `habito-recomendado`, **KZ019**); en los personalizados, sí (§4, §6.4, §8).
  4. Error nuevo: `habito-recomendado` (KZ019) (§3).
- **Cambios de la 1.8 respecto a la 1.7** (analítica del HomeLab; pedido de Jael el 28-nov):
  1. **`GET /admin/analitica`** (nuevo): devuelve **toda** la analítica del panel en un solo JSON: resumen (KPIs y regiones), los 8 indicadores (I1–I8) y el estado del ETL. Lo arma el ETL del HomeLab en la colección `panel_admin` de MongoDB; la API solo lo lee (§6.10).
  2. **Se quita `GET /admin/indicadores/{codigo}`**: los mismos documentos vienen dentro de `/admin/analitica`, en `indicadores`.
  3. **El ETL corre al encender el HomeLab y cada 3 horas** (antes, una vez al día a las 09:00 UTC). Con el HomeLab apagado, `/admin/analitica` y `/laboratorio/perspectivas` responden 503 `analitica-no-disponible` y la app muestra lo último guardado (§3, §6.8, §6.12).
  4. **Perspectivas:** el ETL ya manda campos extra que la API usa para elegir los hábitos relacionados por **subcategoría**: `rango_evidencia` (`subcategoria_clave`, `unidad_base`, `periodo`, `maximo`), `habito_formado` (`categoria`, `subcategoria`, `subcategoria_clave`) y `capsula_cercana` (`subcategoria`) (§6.8).
  5. Los indicadores traen `pregunta`, `ejes` y `nota` (por qué falta un grupo o la serie está vacía) (§6.10).
- **Cambios de la 1.7 respecto a la 1.6** (revisión de Jael de la app; base: `db/cambios/2026-11-27_recomendaciones.sql`):
  1. **Hábitos recomendados:** `GET /habitos/recomendados` devuelve 100 hábitos saludables (20 por categoría, repartidos por subcategoría) con nombre, meta, frecuencia, momento sugerido y por qué. Se crean con `POST /habitos` mandando solo `recomendacion_id` y `prioridad`: la base copia lo demás (§6.4).
  2. **Hábito:** trae `recomendacion_id` (`null` si es personalizado) (§5).
  3. **Días protegidos:** `GET /habitos/{id}/protegidos?desde=&hasta=` para el escudo del calendario (§6.4).
  4. **Fuentes:** `GET /fuentes` (las 53 de la investigación) para la sección "Acerca de Kaizen". La app ya **no** muestra la cita fuera del detalle del hábito (§6.14, §8).
  5. **Administración:** `GET /admin/recomendaciones` y `PUT /admin/recomendaciones/{clave}` (§6.10).
  6. Error nuevo: `recomendacion-no-disponible` (KZ018) (§3).
- **Cambios de la 1.6 respecto a la 1.5** (respaldo científico, por la retroalimentación del profesor del 26-nov; el porqué de cada regla está en `Evidencias_generales/12_investigacion_cientifica/`, fuentes F01–F52; la base ya está en el clúster: `db/cambios/2026-11-27_evidencia_cientifica.sql`):
  1. **Catálogo jerárquico:** `GET /categorias` devuelve 5 categorías (con `clave`, `color` e `icono`) y sus 22 subcategorías, cada una con sus unidades permitidas y su rango científico (§6.3).
  2. **Hábito:** se crea con `subcategoria_id` (ya no con `categoria_id`; la categoría la fija la base), `prioridad` (1–3) e `intencion` ("Después de ___"). La unidad debe ser una de las permitidas (**KZ016**). El objeto trae `evaluacion` (zona según la evidencia) y `racha.protegida_esta_semana` (§4, §5, §6.4).
  3. **`POST /habitos/evaluar`:** evalúa una meta antes de crear el hábito (aviso de exceso y "Usar X") (§6.4).
  4. **Escalera v2:** la sugerencia trae `motivo` (`cumplimiento_alto`, `cumplimiento_bajo`, `excede_maximo`) y la `cita`; `cumplimiento_14d` puede ser `null` cuando el motivo es `excede_maximo` (§5, §6.6).
  5. **Protector de racha** (1 día fallado por semana no la rompe) y **cápsulas 7/30/66** (el 21 desaparece) (§4, §5).
  6. **`GET /habitos?fecha=`** ordena por prioridad y después por nombre (§6.4).
  7. **Logros:** `GET /logros` (§6.13) y tarea semanal `logros` (§6.12).
  8. **Progreso:** bloque `actividad_semanal` para la meta semanal de la OMS (§6.7). **Laboratorio:** perspectivas `rango_evidencia` y `habito_formado` (§6.8).
  9. **Administración:** subcategorías y referencias científicas (§6.10); indicadores **I7** (hábitos por zona de la evidencia) e **I8** (retención con y sin logros).
  10. Errores nuevos: `unidad-no-permitida` (KZ016) y `subcategoria-inactiva` (KZ017) (§3).
- **Cambios de la 1.5 respecto a la 1.4** (acordado entre Jael y Jesús Ángel):
  1. **Contraseña de 18 a 128 caracteres** (antes 12–128), en el registro, al restablecerla y al cambiarla (§2.3, §4). Las cuentas de prueba del poblador ya existentes no cambian: la política aplica al crear o cambiar la contraseña.
- **Cambios de la 1.4 respecto a la 1.3** (MongoDB; detalle completo en `MongoDB_analitica_y_ETL.pdf`):
  1. `GET /laboratorio/perspectivas`: cada perspectiva trae `categoria` y la lista `habitos` (la arma la API desde PostgreSQL), en lugar de `habito_id`/`habito_nombre`, porque MongoDB no guarda ids ni nombres de hábitos (§6.8).
  2. `GET /admin/indicadores/{codigo}`: la forma de cada elemento de `series` depende del indicador, y los 6 los calcula el ETL en la colección `indicadores` (§6.10).
  3. Nueva variable `KAIZEN_ANALITICA_HMAC_KEY`: la usa la API para calcular el seudónimo `usuario_sdn` y buscar las perspectivas del usuario.
- **Cambios de la 1.3 respecto a la 1.2:**
  1. **Zona horaria (corrige un error real):** la app manda la cabecera `X-Zona-Horaria` (IANA) en **todas** las peticiones y la API la fija en cada transacción. Sin esto, entre las 18:00 y las 24:00 de México la racha vigente se ve en 0, porque la base cree que ya es "mañana" (UTC). Ver §1.1.
  2. **Llaves de firma:** los JWT llevan en la cabecera `kid`; la llave privada viene de `KAIZEN_JWT_LLAVE_PRIVADA` (§2.1).
  3. **Tareas programadas:** no son endpoints; corren en nodo1 con el rol `kaizen_tareas` (§6.12).
- **Cambios de la 1.2 respecto a la 1.1** (no cambian la base de datos):
  1. El token de acceso lleva el claim `sid`: el `jti` de la sesión (`sesion.jti`) con la que se emitió. Con él, `PUT /cuenta/contrasena` sabe cuál es la sesión actual y cierra solo las demás (§2.1, §6.2).
  2. Se aclaró qué fechas se aceptan. El rango hoy-1 a hoy+1 aplica **solo** al parámetro `?fecha=` ("hoy"). Un check-in (`POST /registros` y `/registros/lote`) se acepta con **cualquier fecha** desde el día en que se creó el hábito hasta hoy+1, para que la cola sin conexión pueda enviar días atrasados (§1, §4, §6.5).
- **Para quién:** Jesús Ángel (API en FastAPI) y Samuel (app Flutter). Los dos programan contra **este** documento: la app con sus repositorios *fake* y la API con sus pruebas.
- **Base de datos:** describe la estructura que ya está en el clúster, con los cambios del 23-nov (Escalera por hábito, suspensión, categorías administrables, recuperación de contraseña) y los del 27-nov (catálogo jerárquico, referencias científicas, Escalera v2, protector de racha, logros).
- **Cómo se cambia:** un cambio de forma (campo, ruta o código de error) se acuerda entre los dos y se sube en un PR que actualice este archivo. Cuando exista, `docs/api/openapi.json` (generado por FastAPI) debe coincidir con este contrato, y una prueba lo vigila.

---

## 1. Convenciones generales

| Tema | Regla |
|---|---|
| URL base | Producción: `https://proyecto-kaizen.northcentralus.cloudapp.azure.com/api/v1` · Local: `http://localhost:8000/api/v1` |
| Formato | JSON en UTF-8. Petición con `Content-Type: application/json`. Nombres de campos en `snake_case` y en español |
| Campos de más | **Se rechazan con 422** (Pydantic `extra="forbid"`). La app manda solo los campos de este contrato. Nunca manda `usuario_id` ni `region`: salen del token |
| Identificadores | UUID v4 en texto. El `id` de un check-in lo **genera la app** (idempotencia) |
| Fechas | `fecha`: `YYYY-MM-DD` (fecha **local del usuario**). Instantes: ISO 8601 en UTC con `Z` (`2026-11-23T18:04:05Z`) |
| Números | `meta` y `valor`: número JSON con hasta 2 decimales (`10`, `12.5`). Porcentajes: 0–100 con 2 decimales |
| Paginación | `?pagina=1&por_pagina=20` (máximo 100). Respuesta: `{"elementos": [...], "pagina": 1, "por_pagina": 20, "total": 134}` |
| Vacíos | Las listas vacías son `[]`, nunca `null`. Un campo opcional sin valor va como `null` |
| Caché | `Cache-Control: no-store` en `/auth/*` y `/cuenta*`. `GET /categorias`: `max-age=3600` |
| Idempotencia | `POST /registros` y `POST /registros/lote` se pueden reenviar sin duplicar (mismo `id` = mismo check-in). Las demás operaciones **no** se reintentan solas |
| Zona horaria | **Cabecera `X-Zona-Horaria` obligatoria** en todas las peticiones (detalle en §1.1). Además, el servidor trabaja en UTC: cuando importa "hoy", la app manda su fecha local en el parámetro `?fecha=` (`GET /habitos`, `GET /habitos/{id}`, `GET /progreso`). **Solo ese parámetro** debe estar entre hoy-1 y hoy+1 (UTC), porque representa "hoy" en cualquier zona horaria de México y LATAM; fuera de ese rango → 422 `fecha-fuera-de-rango`. Las fechas de los check-ins y de los rangos `desde`/`hasta` **no** tienen ese límite (ver §4) |

### 1.1 Zona horaria del usuario

**El problema.** La base trabaja en UTC y varias reglas usan "hoy" (`current_date`):
- la racha vigente (`v_racha_vigente`);
- la validación de fecha futura de un check-in;
- el cumplimiento de la Escalera;
- la fecha de creación de un hábito (`fecha_creacion::date`).

A las 19:00 de la Ciudad de México ya es el día siguiente en UTC. Un usuario que todavía no marca su hábito de hoy ve su **racha en 0** desde las 18:00 hasta la medianoche, aunque el día no ha terminado. Se comprobó en la base el 23-nov a las 23:02 h de México: la misma racha se veía en **0** sin arreglo y en **10** con el arreglo. El script está en `postgres/cambios/demo_zona_horaria.sql` del entorno local.

**El arreglo** (no cambia la base):

| Quién | Qué hace |
|---|---|
| App | Manda `X-Zona-Horaria: America/Mexico_City` (la zona IANA del dispositivo; en Flutter, con el paquete `flutter_timezone`) en **todas** las peticiones, desde el interceptor de `dio` |
| API | Valida la zona contra `zoneinfo.available_timezones()`. Si falta, usa `America/Mexico_City`; si es inválida, responde 422 `validacion` (`campo: "X-Zona-Horaria"`) |
| API | En **cada** transacción, junto al `set_config` de la RLS, ejecuta `SELECT set_config('TimeZone', %s, true)` con la zona como parámetro. El `true` la limita a esa transacción (seguro con el pool) y la base calcula "hoy" en la hora del usuario |
| API | El rango de `?fecha=` (hoy-1 a hoy+1) se valida contra la fecha **en la zona del usuario** |
| Tareas | La Escalera diaria corre a las **08:00 UTC** (02:00 en México, 05:00 en Argentina): a esa hora el día anterior ya terminó en toda la región. No se corre a las 00:00 UTC, cuando en México todavía son las 18:00 |

Los instantes (`registrado_en`, `creada_en`, …) siguen viajando en UTC con `Z`. La zona horaria **no se guarda** en la base: solo vive en la petición.

## 2. Autenticación y sesión

### 2.1 Tokens

| Token | Vida | Contenido (claims) | Dónde lo guarda la app |
|---|---|---|---|
| Acceso | **15 min** | `sub` (id de usuario), `region`, `rol` (`usuario` \| `admin`), `jti` (propio del token de acceso), **`sid`** (= `sesion.jti` del token de renovación emitido junto con él), `iat`, `exp`, `typ: "acceso"` | Solo en memoria |
| Renovación | **7 días** | `sub`, `region`, `jti` (= `sesion.jti`), `fam` (familia), `iat`, `exp`, `typ: "renovacion"` | Android: Keystore · iOS/macOS: Keychain · Linux: libsecret · Windows: Credential Manager · **Web: solo en memoria** |

- Los dos son JWT firmados con **EdDSA (Ed25519)**. La API verifica fijando `algorithms=["EdDSA"]` y el `typ`.
- **Llave:** `KAIZEN_JWT_LLAVE_PRIVADA` es la semilla Ed25519 de 32 bytes en base64 (`Ed25519PrivateKey.from_private_bytes(base64.b64decode(...))`). La pública se deriva de ella. La cabecera del JWT lleva `kid` = `KAIZEN_JWT_KID`, para poder rotar la llave más adelante. En producción la llave vive en nodo1 (`/etc/kaizen/api.env`); en local se usa la **de desarrollo** del `.env` (un token local no sirve en producción, ni al revés).
- Cada petición protegida manda `Authorization: Bearer <token_acceso>`.
- **`sid`:** login, registro y renovar emiten el par de tokens juntos. El `sid` del token de acceso es el `jti` del token de renovación del mismo par, es decir, la fila de `sesion` que se acaba de insertar. La app no lo usa: solo lo lee la API.
- **Rotación:** cada `POST /auth/renovar` revoca el token de renovación usado y entrega un par nuevo de la misma familia. Si alguien presenta un token **ya rotado**, la API revoca la familia completa y responde `401 token-reutilizado`. La app manda a `/login`.
- **Una cuenta suspendida** no puede iniciar ni renovar sesión: la base lo impide (KZ012). Al suspenderla se revocan sus sesiones. El token de acceso que ya tenga vence en ≤ 15 min.
- **Interceptor de la app:** ante un 401 en cualquier ruta (menos `/auth/*`), llama **una sola vez** a `/auth/renovar`, con un candado para que no haya dos renovaciones a la vez, y repite la petición. Si falla, cierra la sesión.

### 2.2 Límites de tasa

| Dónde | Límite | Qué pasa al pasarse |
|---|---|---|
| Nginx · `/auth/login`, `/auth/registro`, `/auth/recuperar`, `/auth/restablecer` | 5 por minuto por IP (ráfaga 5) | 429 |
| Nginx · `/auth/renovar`, `/auth/salir` | 30 por minuto por IP (ráfaga 10) | 429 |
| Nginx · resto de `/api/` | 10 por segundo por IP (ráfaga 20) | 429 |
| API · registro | 3 por hora por IP | 429 |
| API · login | Tras **10 fallos** la cuenta se bloquea 15 min (`usuario.bloqueado_hasta`) | 429 `cuenta-bloqueada` con `Retry-After` |
| Base · recuperación | 3 solicitudes por hora por cuenta (en silencio: la respuesta no cambia) | — |

Los 429 de Nginx también llegan como `application/problem+json` (`type: demasiadas-peticiones`). La app respeta `Retry-After` cuando viene.

### 2.3 Política de contraseña

- De **18 a 128 caracteres**, sin reglas de composición (ASVS 2.1).
- No puede ser igual al correo y se rechaza si está en la lista de contraseñas comunes que lleve la API.
- La app valida la longitud; la API valida todo. Error: `422 validacion` con `errores[].campo = "contrasena"`.

## 3. Errores

Todas las respuestas de error usan `application/problem+json` (RFC 9457):

```json
{
  "type": "https://kaizen.app/errores/capsula-sellada",
  "title": "La cápsula aún está sellada",
  "status": 409,
  "detail": "Racha 9 de 21",
  "id_peticion": "7f3c2a9e-…",
  "errores": [{"campo": "mensaje", "detalle": "Máximo 4096 bytes"}]
}
```

- `errores` solo aparece en los 422 de validación.
- Algunos tipos agregan campos (`racha`, `objetivo` en `capsula-sellada`).
- Un 500 **nunca** trae la traza: solo `id_peticion`, para buscarla en las bitácoras.

| `type` (sufijo) | HTTP | Origen | Qué hace la app |
|---|---|---|---|
| `validacion` | 422 | Pydantic, **KZ011** o `X-Zona-Horaria` inválida | Muestra el error junto al campo |
| `region-invalida` | 422 | **KZ002** | "País o estado fuera del servicio" |
| `fecha-fuera-de-rango` | 422 | **KZ003** | "Fecha no válida" |
| `categoria-inactiva` | 422 | **KZ014** | Recarga `/categorias` |
| `subcategoria-inactiva` | 422 | **KZ017** | Recarga `/categorias` |
| `unidad-no-permitida` | 422 | **KZ016** | Muestra solo las unidades de la subcategoría (no debería pasar si usa `/categorias`) |
| `recomendacion-no-disponible` | 422 | **KZ018** | La recomendación se desactivó: recarga `/habitos/recomendados` |
| `habito-recomendado` | 409 | **KZ019** (v1.9) | "Un hábito recomendado conserva su categoría, subcategoría y unidad" |
| `enlace-invalido` | 400 | **KZ015** | "El enlace no es válido o ya venció"; ofrece pedir otro |
| `credenciales-invalidas` | 401 | API | "Correo o contraseña incorrectos" (mismo texto exista o no la cuenta) |
| `token-invalido` | 401 | API | Renovar una vez; si falla, `/login` |
| `token-reutilizado` | 401 | API | Cerrar sesión con aviso de seguridad |
| `consentimiento-requerido` | 403 | **KZ008** | Abrir el diálogo de consentimiento de señales |
| `rol-insuficiente` | 403 | API o **KZ010** | Ocultar la opción de admin |
| `cuenta-suspendida` | 403 | API o **KZ012** | "Tu cuenta está suspendida. Contacta al administrador" |
| `no-encontrado` | 404 | **KZ004** o API | "No encontrado". También para recursos de **otro** usuario (anti-IDOR) |
| `registro-rechazado` | 409 | **KZ001** | "No fue posible completar el registro" (texto genérico a propósito) |
| `capsula-sellada` | 409 | **KZ005** | "Racha 9 de 21" (usa `racha` y `objetivo`) |
| `sugerencia-resuelta` | 409 | **KZ005** | Refresca la Escalera |
| `operacion-no-permitida` | 409 | **KZ006** | Mensaje de regla (p. ej., la meta solo cambia con la Escalera) |
| `habito-archivado` | 409 | **KZ007** | "El hábito está archivado" |
| `nombre-duplicado` | 409 | **KZ013** | "Ya existe una categoría con ese nombre" |
| `cuenta-bloqueada` | 429 | API | Muestra el tiempo de `Retry-After` |
| `demasiadas-peticiones` | 429 | Nginx o API | Espera `Retry-After` y reintenta |
| `primario-no-disponible` | 503 | API (failover) | Reintenta 3 veces (0.2/0.4/0.8 s ± azar); si sigue, encola el check-in o muestra la caché |
| `analitica-no-disponible` | 503 | API (HomeLab caído) | Laboratorio y panel muestran lo último guardado |
| `servicio-no-disponible` | 502/503 | Nginx (API apagada) | Banner "Servicio no disponible"; modo sin conexión |
| `error-interno` | 500 | API | "Algo salió mal" + `id_peticion` |

## 4. Valores permitidos y validaciones

Son los mismos límites que hace cumplir la base. Si la app los valida antes, el usuario ve el error sin esperar al servidor.

| Campo | Regla |
|---|---|
| `nombre` (usuario) | 1–80 caracteres |
| `email` | Formato `x@y.z`. Se normaliza: sin espacios y en minúsculas |
| `contrasena`, `nueva` | 18–128 caracteres; distinta del correo; no puede estar en la lista de contraseñas comunes (la revisa la API) |
| `pais`, `estado` | Solo los de `paises_estados.json` (México con estado ISO 3166-2, o uno de 19 países de LATAM sin estado) |
| `region` | `MX-NORTE` · `MX-CENTRO-SUR` · `LATAM` (la calcula la base; la app solo la muestra) |
| `habito.nombre` | 1–60 caracteres |
| `habito.subcategoria_id` | Obligatoria; una subcategoría **activa** de `/categorias` (KZ017). La categoría del hábito es la de su subcategoría |
| `habito.unidad` | Una de las `unidades` de su subcategoría (KZ016). Cambiar de subcategoría exige mandar una unidad válida para la nueva |
| `habito.meta` | > 0, hasta 2 decimales, dentro de `minimo`–`maximo` de su unidad (KZ011). **Solo se fija al crear**; después solo cambia aceptando una sugerencia de la Escalera. Una meta excesiva **se acepta** (autonomía del usuario): la app avisa antes y la Escalera propone bajar desde el primer día |
| `habito.prioridad` | `1` alta · `2` media (por omisión) · `3` baja |
| `habito.intencion` | Opcional, 1–120 caracteres ("Después de desayunar") |
| `frecuencia.tipo` | `diaria` · `dias_semana` · `n_por_semana` |
| `frecuencia.dias_semana` | Máscara 1–127: lunes = 1, martes = 2, miércoles = 4, jueves = 8, viernes = 16, sábado = 32, domingo = 64 (L–V = 31). Solo con `dias_semana` |
| `frecuencia.veces_semana` | 1–7. Solo con `n_por_semana` |
| `escalera_activa` | Booleano, por omisión `true`. Al apagarla o al archivar el hábito, su sugerencia pendiente se marca `expirada` |
| `registro.valor` | ≥ 0, hasta 2 decimales, opcional |
| `registro.origen` | `manual` · `rapido` · `offline` (la cola sin conexión manda `offline`) |
| `registro.fecha` | Cualquier fecha **desde el día de creación del hábito hasta hoy+1** (UTC); el hábito no puede estar archivado. **No** se limita a hoy-1: la cola sin conexión envía la fecha original del check-in aunque tenga días de atraso. La base lo hace cumplir (KZ003, KZ007) |
| `desde`, `hasta` | `desde` ≤ `hasta`, máximo 366 días entre ambos; pueden ser fechas pasadas |
| `animo`, `energia` | Enteros 1–5 |
| `capsula.mensaje` | 1 a 4,096 **bytes** en UTF-8 (un emoji ocupa 4) |
| `capsula.racha_objetivo` | `7` · `30` · `66` (el 21 no tiene sustento científico; las de 21 pasaron a 30) |
| `categoria.nombre` | 2–40 caracteres; única sin importar mayúsculas |
| `suspension.motivo` | 3–200 caracteres |
| Sugerencia `estado` | `pendiente` · `aceptada` · `rechazada` · `expirada` |
| Sugerencia `motivo` | `cumplimiento_alto` · `cumplimiento_bajo` · `excede_maximo` · `cumplimiento` (regla anterior al 27-nov) |
| Evaluación `zona` | `bajo` · `optimo` · `alto` · `excesivo` · `sin_referencia` |
| Cápsula `estado` | `sellada` · `abierta` |

## 5. Objetos que se repiten

```jsonc
// Habito
{
  "id": "1c9e…", "nombre": "Leer", "unidad": "páginas", "meta": 15, "nivel": 3,
  "categoria": {"id": "5b1e…", "clave": "educacion", "nombre": "Educación", "color": "#2563EB", "icono": "school"},
  "subcategoria": {"id": "9a0d…", "clave": "lectura", "nombre": "Lectura", "icono": "menu_book", "sentido": "aumentar"},
  "prioridad": 2, "intencion": "Al llegar a casa",
  "recomendacion_id": null,                                              // v1.7: id de la recomendación de origen
  "frecuencia": {"tipo": "dias_semana", "dias_semana": 31, "veces_semana": null},
  "escalera_activa": true, "activo": true, "fecha_creacion": "2026-09-01T14:00:00Z",
  "racha": {"actual": 5, "maxima": 12, "ultima_fecha": "2026-11-22",
            "protegida_esta_semana": false},                             // de v_racha_vigente (protector_usado_semana)
  "evaluacion": Evaluacion,                                              // de v_habito_evidencia
  "hoy": {"fecha": "2026-11-23", "programado": true,
          "registro": {"id": "…", "cumplido": true, "valor": 18}}        // null si aún no hay check-in
}

// Registro (check-in)
{"id": "…", "habito_id": "…", "fecha": "2026-11-23", "cumplido": true, "valor": 18,
 "origen": "manual", "registrado_en": "2026-11-23T14:05:00Z"}

// Evaluacion (fn_evaluar_meta / v_habito_evidencia). Rangos en la unidad del hábito y POR SESIÓN (por día programado)
{"zona": "bajo", "sentido": "aumentar",
 "volumen": 131.25, "unidad_base": "min", "periodo": "semana",      // 15 páginas × 1.25 min × 7 días
 "optimo_desde": 24, "optimo_hasta": 48, "maximo": null,           // en páginas por día
 "meta_sugerida": 24,                                               // bajo: "hacia X" · excesivo: "Usar X" · reducir/alto: hacia el óptimo
 "paso": 1, "cita": "Bavishi 2016: beneficio mayor con más de 3.5 h/semana (≈30 min/día)",
 "fuentes": "F28, F29", "url": "https://pmc.ncbi.nlm.nih.gov/articles/PMC5105607", "confianza": "baja",
 "nota": "Asociación observacional. Páginas → minutos con 238 palabras/min (Brysbaert 2019)."}
// zona "sin_referencia": solo trae zona, sentido y paso (subcategorías sin rango o unidades sin conversión, como km)

// Sugerencia de la Escalera
{"id": "…", "habito_id": "…", "habito_nombre": "Leer", "tipo": "subir", "motivo": "cumplimiento_alto",
 "meta_actual": 15, "meta_propuesta": 17, "cumplimiento_14d": 92.86,   // null si motivo = excede_maximo
 "cita": "Bavishi 2016: …",                                           // de referencia_cientifica (null sin rango)
 "estado": "pendiente", "creada_en": "2026-11-23T03:00:00Z", "resuelta_en": null}

// Capsula (sin el mensaje)
{"id": "…", "habito_id": "…", "habito_nombre": "Tomar agua", "racha_objetivo": 30,
 "progreso": 9,                 // racha máxima desde que se selló (fn_rachas desde creada_en)
 "se_puede_abrir": false, "estado": "sellada", "tiene_foto": true,
 "creada_en": "…", "abierta_en": null}

// Tokens (respuesta de login, registro y renovar)
{"token_acceso": "eyJ…", "token_renovacion": "eyJ…", "tipo": "Bearer", "expira_en": 900,
 "usuario": {"id": "…", "nombre": "Daniela", "rol": "usuario", "region": "MX-NORTE"}}
```

---

## 6. Endpoints

Rol: **público** (sin token) · **usuario** (cualquier sesión) · **admin** (`rol = admin` en el token; la API lo vuelve a verificar y, en las operaciones de escritura, también la base).

### 6.1 Autenticación (`/auth`)

#### `POST /auth/registro` · público
```json
{"nombre": "Daniela", "email": "dani@correo.com", "contrasena": "…", "pais": "MX", "estado": "JAL",
 "acepta_aviso": true, "consiente_senales": false}
```
- `estado` es obligatorio si `pais = MX` y debe ser `null` en otro caso. `acepta_aviso` debe ser `true` (si no, 422).
- **201** → Tokens (ya queda con la sesión iniciada).
- Errores: 422 `validacion` o `region-invalida` · 409 `registro-rechazado` · 429.
- BD: Argon2id + HMAC del correo → `CALL sp_registrar_usuario(...)` → `INSERT sesion`.

#### `POST /auth/login` · público
```json
{"email": "dani@correo.com", "contrasena": "…"}
```
- **200** → Tokens.
- Errores: 401 `credenciales-invalidas` · 403 `cuenta-suspendida` (solo si la contraseña fue correcta) · 429 `cuenta-bloqueada`.
- BD: `directorio_usuarios` (por HMAC) → `set_config` → `usuario` → `UPDATE intentos_fallidos / bloqueado_hasta` → `INSERT sesion` → bitácora `auth.login`.

#### `POST /auth/renovar` · token de renovación
```json
{"token_renovacion": "eyJ…"}
```
- **200** → Tokens nuevos.
- Errores: 401 `token-invalido` o `token-reutilizado` · 403 `cuenta-suspendida`.

#### `POST /auth/salir` · usuario
```json
{"token_renovacion": "eyJ…"}
```
- **204**. Revoca esa sesión. La app borra sus tokens aunque la petición falle.

#### `POST /auth/recuperar` · público (B4b)
```json
{"email": "dani@correo.com"}
```
- **202** siempre, con el mismo cuerpo exista o no la cuenta: `{"detalle": "Si el correo está registrado, te enviamos un enlace."}`.
- La API genera 32 bytes aleatorios (`secrets.token_urlsafe(32)`) y llama a `CALL sp_solicitar_recuperacion(hmac, sha256_hex(token), ip, NULL, NULL)`. Si `p_enviar` es `true`, manda el correo **en segundo plano**, para que el tiempo de respuesta no delate si la cuenta existe.
- Correo: asunto "Restablece tu contraseña de Kaizen", saludo con `p_nombre` y enlace `KAIZEN_URL_RESTABLECER?token=<token>`, vigente **15 min** y de **un solo uso**.

#### `POST /auth/restablecer` · público (B4b)
```json
{"token": "…", "nueva": "…"}
```
- **204**. Cambia la contraseña, desbloquea la cuenta y **cierra todas las sesiones**.
- Errores: 400 `enlace-invalido` · 422 `validacion` (política de contraseña).
- BD: `CALL sp_restablecer_contrasena(sha256_hex(token), argon2(nueva), ip)`.
- App: ruta `/restablecer?token=` (web). En móvil el enlace abre el navegador con la versión web.

### 6.2 Cuenta (`/cuenta`) · usuario · ARCO

| Método y ruta | Cuerpo | Respuesta | BD |
|---|---|---|---|
| `GET /cuenta` | — | 200 `{"id","nombre","email","pais","region","rol","fecha_registro","consentimiento_senales": true, "consentimiento_senales_en": "…"}` | `usuario` |
| `PATCH /cuenta` | `{"nombre": "…"}` | 200 = `GET /cuenta` | `UPDATE usuario (nombre)` |
| `PUT /cuenta/contrasena` (B4a) | `{"actual": "…", "nueva": "…"}` | 204; revoca **las demás** sesiones y la actual sigue abierta · 401 `credenciales-invalidas` (cuenta para el bloqueo) · 422 | `UPDATE usuario (password_hash)`, y luego `UPDATE sesion SET revocada_en = now() WHERE region = :region AND usuario_id = :sub AND revocada_en IS NULL AND familia <> (SELECT familia FROM sesion WHERE region = :region AND jti = :sid)`, con `:sid` tomado del token de acceso |
| `PUT /cuenta/consentimientos` | `{"senales": false}` | 200 `{"senales": false, "senales_borradas": 42}` | `true` → `UPDATE consentimiento_senales_en = now()` · `false` → `CALL sp_retirar_consentimiento_senales` |
| `GET /cuenta/datos` | — | 200 JSON descargable (`Content-Disposition: attachment; filename="kaizen-mis-datos.json"`) con cuenta, hábitos, registros, niveles, sugerencias, señales y cápsulas (solo con el mensaje de las **abiertas**) | Lecturas con RLS |
| `DELETE /cuenta` | `{"contrasena": "…"}` | 204 · 401 | `CALL sp_eliminar_cuenta` (borra todo en cascada; la bitácora conserva el evento) |

> No se puede cambiar el correo ni el país desde la app: cambiar la región es mover al usuario de fragmento (la base lo impide, KZ006). Si un usuario lo pide, lo atiende el administrador.

### 6.3 Categorías

#### `GET /categorias` · usuario (B1)
```json
[{"id": "…", "clave": "ejercicio", "nombre": "Ejercicio", "color": "#D9480F", "icono": "fitness_center",
  "subcategorias": [
    {"id": "…", "clave": "aerobico_moderado", "nombre": "Aeróbico moderado", "icono": "directions_bike",
     "sentido": "aumentar",
     "unidades": [{"unidad": "min", "factor_a_base": 1, "paso": 5, "minimo": 1, "maximo": 1440},
                  {"unidad": "h", "factor_a_base": 60, "paso": 0.25, "minimo": 0.25, "maximo": 24},
                  {"unidad": "km", "factor_a_base": null, "paso": 0.5, "minimo": 0.5, "maximo": 200}],
     "referencia": {"periodo": "semana", "unidad_base": "min", "optimo_desde": 150, "optimo_hasta": 300,
                    "maximo": 600, "piso_bajada": null,
                    "cita": "OMS 2020: 150–300 min/semana; Lee 2022: sin beneficio extra después de 600",
                    "fuentes": "F11, F12, F13", "url": "https://doi.org/10.1136/bjsports-2020-102955",
                    "confianza": "alta", "nota": "…"}}]}]
```
- Solo categorías y subcategorías **activas**, en el orden de `orden` (Ejercicio, Salud, Educación, Bienestar, Finanzas). Las unidades, en su `orden`.
- `referencia` es `null` en las subcategorías sin rango científico (reducir pantallas, convivencia social, ahorro, control de gastos). Los rangos de `referencia` están en la **unidad base y el periodo** de la referencia; para la unidad y la frecuencia de un hábito, la app usa `POST /habitos/evaluar` o el bloque `evaluacion` del hábito.
- `factor_a_base: null`: esa unidad se puede registrar pero no se compara con la referencia (km, repeticiones).
- El ícono viene de la base (`icono`, nombre de Material Symbols) y el color de la categoría (`color`); la app ya no los deriva del nombre.
- La app guarda el árbol completo en su base local: sin red sigue mostrando los rangos y evaluando metas.
- BD: `categoria`, `subcategoria`, `unidad_subcategoria`, `referencia_cientifica` (SELECT).

### 6.4 Hábitos (`/habitos`) · usuario

| Método y ruta | Cuerpo / parámetros | Respuesta |
|---|---|---|
| `GET /habitos?fecha=2026-11-23&archivados=false` | `fecha`: la fecha local, para calcular `hoy` | 200 `[Habito]` (activos; con `archivados=true`, también los archivados), **ordenados por `prioridad` y después por `nombre`** |
| `POST /habitos/evaluar` | `{"subcategoria_id","unidad","meta","frecuencia": {"tipo","dias_semana","veces_semana"}}` | 200 Evaluacion. No guarda nada. Sirve para el aviso del formulario ("Más de lo recomendado: usar X") · 422 |
| `GET /habitos/recomendados` | — | 200 `[HabitoRecomendado]` (ver abajo), activos, en el orden de la categoría, la subcategoría y la recomendación |
| `POST /habitos` | **Personalizado:** `{"nombre","subcategoria_id","frecuencia": {"tipo","dias_semana","veces_semana"},"meta","unidad","escalera_activa": true,"prioridad": 2,"intencion": null}` · **Recomendado (v1.7):** `{"recomendacion_id": "…", "prioridad": 2, "escalera_activa": true}` (si viene `recomendacion_id`, cualquier otro campo se ignora) | **201** Habito (la base crea el nivel 1 y la racha; con meta excesiva, la Escalera propone bajar en su siguiente corrida) · 422 `subcategoria-inactiva` / `unidad-no-permitida` / `recomendacion-no-disponible` / `validacion` |
| `GET /habitos/{id}?fecha=` | — | 200 Habito · 404 |
| `PATCH /habitos/{id}` | Cualquiera de: `{"nombre","subcategoria_id","unidad","prioridad","intencion","escalera_activa","activo","meta","frecuencia": {"tipo","dias_semana","veces_semana"}}` (v1.9: `meta` y `frecuencia`) | 200 Habito · 404 · 409 `habito-recomendado` (cambiar `subcategoria_id` o `unidad` de un hábito recomendado) · 422 (meta fuera del rango de la unidad, frecuencia incoherente, `categoria_id`). La categoría sigue a la subcategoría. Al cambiar `subcategoria_id` se manda también una `unidad` válida para la nueva. Ver "Editar" abajo |
| `DELETE /habitos/{id}` (v1.9) | — | **204** · 404 (ajeno o inexistente). Borra el hábito y en cascada sus check-ins, racha, niveles, sugerencias y cápsulas; los logros ganados se quedan. BD: `CALL sp_eliminar_habito(region, usuario, habito, ip)` (queda en la bitácora) |
| `GET /habitos/{id}/registros?desde=&hasta=` | Máximo **366 días** | 200 `[Registro]` ordenados por fecha |
| `GET /habitos/{id}/protegidos?desde=&hasta=` (v1.7) | Máximo **366 días** | 200 `{"fechas": ["2026-11-18", …]}`: días fallados que perdonó el protector de racha (escudo en el calendario). Hoy nunca aparece (todavía se puede hacer) · 404 |
| `GET /habitos/{id}/escalera` (B2) | — | 200 ver abajo |

- **Hábito recomendado** (`GET /habitos/recomendados`, de `v_habito_recomendado`):
```json
{"id": "…", "clave": "caminar_rapido", "nombre": "Caminar a paso rápido",
 "categoria": {"id": "…", "clave": "ejercicio", "nombre": "Ejercicio", "color": "#D9480F", "icono": "fitness_center"},
 "subcategoria": {"id": "…", "clave": "aerobico_moderado", "nombre": "Aeróbico moderado", "icono": "directions_walk",
                  "sentido": "aumentar"},
 "unidad": "min", "meta": 30, "frecuencia": {"tipo": "dias_semana", "dias_semana": 31, "veces_semana": null},
 "momento": "Después de comer",
 "porque": "La OMS recomienda de 150 a 300 minutos de actividad moderada a la semana. 30 minutos de lunes a viernes llegan a 150.",
 "fuentes": "F11", "zona": "optimo", "optimo_desde": 30, "optimo_hasta": 60}
```
  `momento` se vuelve la `intencion` del hábito; `porque` no lleva la cita (la app no la muestra; `fuentes` sirve para "Acerca de Kaizen"). `zona` es `optimo` en todas, salvo `sin_referencia` (subcategorías sin rango) y `alto` en "dejar de fumar" (el óptimo es 0 y la Escalera baja poco a poco). `optimo_desde`/`optimo_hasta` van por sesión, en la unidad de la recomendación (`null` sin referencia). Después de crearlo, el hábito es del usuario: puede cambiarle nombre, prioridad e intención como a cualquiera; `recomendacion_id` no cambia.
- **Eliminar (v1.9)** = `DELETE /habitos/{id}`: es lo que ofrece la app ("Eliminar hábito", con confirmación). **Archivar** (`PATCH {"activo": false}`) sigue existiendo en la API para compatibilidad, pero la app ya no lo usa.
- **Editar (v1.9).** En una sola transacción, la API aplica los campos simples con `UPDATE` y, si viene `meta`, llama `CALL sp_cambiar_meta(region, usuario, habito, meta)`:
  - **Meta:** abre un nivel nuevo desde hoy (o corrige el que empezó hoy), valida el rango de la unidad (KZ011 → 422) y expira la sugerencia pendiente de la Escalera. `habito.meta` no se actualiza con `UPDATE` (la base lo rechaza).
  - **Frecuencia:** `UPDATE` de `frecuencia_tipo`, `dias_semana` y `veces_semana` juntos (con la misma regla de coherencia que al crear). La base recalcula la racha con la frecuencia nueva y expira la sugerencia pendiente.
  - **Recomendados** (`recomendacion_id` no nulo): `subcategoria_id`, `categoria_id` y `unidad` son fijos (KZ019 → 409). Se pueden cambiar nombre, meta, frecuencia, prioridad, intención y Escalera.
  - **Personalizados:** todo lo anterior y también la subcategoría y la unidad.
- **Escalera de un hábito** (pantalla 06):
```json
{"habito_id": "…", "escalera_activa": true, "nivel_actual": 3, "meta_actual": 10, "unidad": "min",
 "niveles": [{"nivel": 1, "meta": 7, "desde": "2026-10-03", "hasta": "2026-10-18"},
             {"nivel": 2, "meta": 8.5, "desde": "2026-10-18", "hasta": "2026-11-02"},
             {"nivel": 3, "meta": 10, "desde": "2026-11-02", "hasta": null}],
 "sugerencia_pendiente": {"id": "…", "tipo": "subir", "motivo": "cumplimiento_alto", "meta_propuesta": 11,
                          "cumplimiento_14d": 92.0},
 "evaluacion": Evaluacion,
 "historial": [{"fecha": "2026-11-02", "tipo": "subir", "motivo": "cumplimiento_alto", "de": 8.5, "a": 10, "estado": "aceptada"}]}
```
  Los niveles futuros **no existen** en la base. Si la app quiere mostrar "nivel 3 de 5", dibuja niveles *proyectados* (+10 % cada uno, redondeados al `paso`) **hasta `evaluacion.optimo_hasta`**, los marca como proyección y dibuja la banda de la zona óptima. Si la meta ya está en el óptimo, no proyecta más: muestra "Ritmo ideal según la evidencia".
- BD: `habito`, `v_racha_vigente`, `v_habito_evidencia`, `nivel_habito`, `sugerencia_ajuste`, `fn_dia_programado` (para `hoy.programado`), `fn_evaluar_meta` (para `/habitos/evaluar`), `v_habito_recomendado` (para `/habitos/recomendados`), `fn_dias_protegidos(region, habito, desde, hasta)` (para `/protegidos`). Crear desde una recomendación: `INSERT INTO habito (region, usuario_id, recomendacion_id, prioridad, escalera_activa)`; el trigger `trg_habito_0_recomendacion` copia el resto (KZ018 si no está disponible).

### 6.5 Check-ins (`/registros`) · usuario

#### `POST /registros`
```json
{"id": "uuid-generado-por-la-app", "habito_id": "…", "fecha": "2026-11-23", "cumplido": true, "valor": 18, "origen": "manual"}
```
- **200** `{"id": "…", "racha_actual": 6}`, igual si es nuevo o si se reenvía. Reenviar con otro valor el mismo día **reemplaza** el check-in: gana el último.
- `fecha` es el día **local** del check-in y puede ser de días anteriores (desde la creación del hábito hasta hoy+1). La API no aplica el rango de `?fecha=`.
- Errores: 404 (hábito ajeno o inexistente) · 409 `habito-archivado` · 422 `fecha-fuera-de-rango`.
- BD: `CALL sp_registrar_checkin(region, usuario, id, habito, fecha, cumplido, valor, origen, NULL)`.
- **`cumplido: false` significa "no lo hice"** y cuenta como falla (puede gastar el protector o romper la racha). Para **desmarcar** se usa `DELETE` (abajo).

#### `DELETE /habitos/{habito_id}/registros/{id}` (v1.9) · deshacer un check-in
- **200** `{"id": "…", "racha_actual": 59}`: borra el check-in y el día vuelve a estar **pendiente**. `racha_actual` es la vigente (la que muestra la app).
- **Idempotente:** si el check-in ya no existe (reenvío de la cola), también 200 con la racha.
- 404 si el hábito es ajeno o no existe. Se puede deshacer cualquier día del hábito, no solo hoy.
- BD: `CALL sp_deshacer_checkin(region, usuario, habito, id, NULL)`.

#### `POST /registros/lote` (cola sin conexión)
```json
{"registros": [ /* hasta 100 objetos como el de arriba, con "origen": "offline" */ ]}
```
- **200** siempre que el lote tenga forma válida. Cada elemento se procesa aparte (un `SAVEPOINT` por elemento):
```json
{"resultados": [{"id": "…", "estado": "aceptado", "racha_actual": 6},
                {"id": "…", "estado": "rechazado",
                 "error": {"type": "https://kaizen.app/errores/habito-archivado", "status": 409, "title": "El hábito está archivado"}}]}
```
- La app saca de la cola los `aceptado` y marca los `rechazado` con su motivo (no los reintenta).
- **v1.9 · deshacer sin conexión:** un elemento `{"id": "…", "habito_id": "…", "fecha": "2026-11-28", "deshacer": true}` (sin `cumplido`, `valor` ni `origen`) borra ese check-in con `sp_deshacer_checkin` en su propio `SAVEPOINT`. Responde `aceptado` con `racha_actual`, igual que los demás. Si la cola tiene "marcar" y luego "deshacer" del mismo día, se mandan en ese orden.

### 6.6 Escalera (`/escalera`) · usuario

| Método y ruta | Cuerpo | Respuesta |
|---|---|---|
| `GET /escalera/sugerencias` | — | 200 `[Sugerencia]` pendientes del usuario |
| `POST /escalera/sugerencias/{id}/respuesta` | `{"aceptar": true}` | 200 `{"estado": "aceptada", "nivel": 4, "meta_nueva": 11}` (si rechaza: `nivel` y `meta_nueva` son `null`) · 404 · 409 `sugerencia-resuelta` |

- Las sugerencias las genera la tarea diaria (`sp_generar_sugerencias`), **solo** para hábitos activos con `escalera_activa = true`. Reglas v2 (detalle y fuentes en `02_micro_pasos_y_escalera.md`):
  - meta **excesiva** → bajar al máximo, sin esperar 14 días (`excede_maximo`);
  - ≥ 85 % en 14 días y meta **baja** → subir +10 % redondeado al paso, sin pasar del óptimo ni de +30 % (`cumplimiento_alto`); en el óptimo o arriba **no sube**;
  - < 50 % → bajar −15 % redondeado al paso, sin bajar del `piso_bajada` (sueño 7 h, agua 1.5 L) (`cumplimiento_bajo`);
  - subcategorías `reducir`: la meta es un límite; con ≥ 85 % se baja el límite hacia el óptimo y con < 50 % se relaja +15 % (sin pasar del máximo).
- "Mantener" en la app = `{"aceptar": false}`. La misma sugerencia **no vuelve en 7 días**.
- Aceptar una subida otorga el logro `primer_micro_paso` (lo hace la base).

### 6.7 Progreso · usuario (B3)

#### `GET /progreso?periodo=semana|mes|anio&fecha=2026-11-23`
```json
{"periodo": "semana", "desde": "2026-11-17", "hasta": "2026-11-23",
 "cumplimiento": 82.0, "variacion": 6.0, "habitos_activos": 5,
 "por_dia": [{"fecha": "2026-11-17", "programados": 5, "cumplidos": 3, "cumplimiento": 60.0}],
 "por_habito": [{"habito_id": "…", "nombre": "Leer", "cumplimiento": 85.71}],
 "mejores_rachas": [{"categoria": "Educación", "categoria_clave": "educacion", "racha_maxima": 34}],
 "crecimiento_metas": 18.0,
 "actividad_semanal": {"semana": "2026-W48", "minutos_moderados": 95, "minutos_vigorosos": 20,
                       "equivalente_moderado": 135, "recomendado_desde": 150, "recomendado_hasta": 300,
                       "cita": "OMS 2020: 150–300 min/semana"}}
```
- `actividad_semanal` es siempre la semana ISO de `fecha` (lunes a domingo): suma `valor` (o la meta si `valor` es null) de los check-ins cumplidos de las subcategorías `aerobico_moderado` y `vigoroso` con unidad convertible; 1 min vigoroso = 2 moderados (OMS). Alimenta el widget "Meta semanal OMS" y el logro `semana_oms`. Si el usuario no tiene hábitos aeróbicos, es `null`.
- La semana va de lunes a domingo. `variacion` compara con el periodo anterior. `crecimiento_metas` compara la meta vigente con la del nivel 1.
- **Nulos (aclaración del 29-nov, como lo implementó la API):** `cumplimiento` es `null` en los días de `por_dia` que todavía no llegan y en un hábito o periodo sin días programados; `crecimiento_metas` y `variacion` son `null` si no hay con qué comparar. La app los dibuja como "sin dato" (no como 0 %).
- La barra L–D de "Hoy" y "Mi semana" usan `periodo=semana`.
- BD: `registro`, `habito`, `fn_dia_programado`, `fn_cumplimiento`, `v_racha_vigente`, `nivel_habito`.

### 6.8 Señales y Laboratorio · usuario (F2)

| Método y ruta | Cuerpo / parámetros | Respuesta |
|---|---|---|
| `POST /senales` | `{"fecha": "2026-11-23", "animo": 4, "energia": 3}` | 200 la señal guardada. Si ya hay una ese día, se reemplaza · 403 `consentimiento-requerido` |
| `GET /senales?desde=&hasta=` | Máximo 366 días | 200 `[{"fecha","animo","energia"}]` |
| `GET /laboratorio/perspectivas?semana=2026-W47` | Semana ISO; por omisión, la última completa | 200 ver abajo · 503 `analitica-no-disponible` |

```json
{"semana": "2026-W47", "datos_suficientes": true, "generado_en": "2026-11-24T09:03:00Z",
 "perspectivas": [{"tipo": "asociacion", "categoria": "Ejercicio", "variable": "energia", "delta": 0.8,
                   "dias_con": 9, "dias_sin": 8,
                   "habitos": [{"id": "1c9e…", "nombre": "Caminar"}],
                   "texto": "Los días que cumples tus hábitos de Ejercicio, tu energía promedio es 0.8 puntos mayor"}]}
```
- `tipo`: `asociacion` · `franja_horaria` (con `franja`: `manana`/`tarde`/`noche`) · `riesgo_abandono` (con `cumplimiento_7d`, `pendiente_14d`) · `capsula_cercana` (con `racha_objetivo`, `dias_restantes`) · **`rango_evidencia`** (con `subcategoria`, `zona`, `volumen`, `optimo_desde`, `optimo_hasta`, `cita`: "Llevas 120 min de actividad esta semana; la OMS recomienda 150–300") · **`habito_formado`** (con `dias`: llegó a 66 días, la mediana científica). Los campos que no aplican a un tipo se omiten.
- **v1.8 · qué guarda el ETL y qué agrega la API.** MongoDB no guarda textos, ids ni nombres de hábitos. Por cada perspectiva la API (1) arma `habitos` con los hábitos **activos** del usuario: por `subcategoria_clave` (o `subcategoria`) si viene, y si no por `categoria`; (2) arma `texto`; y (3) en `rango_evidencia` arma la frase de `cita` con el volumen y la unidad, y la cita corta de la fuente se queda solo en el detalle del hábito (regla del 27-nov). Campos que manda el ETL además de los de arriba: `rango_evidencia` → `subcategoria_clave`, `unidad_base` (`min`, `h`, `L`…), `periodo` (`semana`: `volumen` es el total de la semana; `dia`: promedio diario), `maximo`; `habito_formado` → `categoria`, `subcategoria`, `subcategoria_clave`; `capsula_cercana` → `subcategoria`.
- La API busca el documento por `usuario_sdn = HMAC-SHA256(KAIZEN_ANALITICA_HMAC_KEY, str(usuario_id).lower())` y completa `habitos` y `texto` con datos de PostgreSQL.
- Con menos de 14 días de datos: `datos_suficientes: false` y `perspectivas: []`.
- La app muestra siempre la leyenda "asociaciones, no causas".
- BD: `senal_diaria` (PostgreSQL) · `perspectivas_semanales` (MongoDB, usuario `kaizen_api` de solo lectura).

### 6.9 Cápsulas (`/capsulas`) · usuario (F3)

| Método y ruta | Cuerpo | Respuesta |
|---|---|---|
| `POST /capsulas` | `{"habito_id": "…", "mensaje": "…", "racha_objetivo": 30, "tiene_foto": true}` | **201** Capsula · 404 · 422 (`racha_objetivo` solo 7, 30 o 66) |
| `GET /capsulas?estado=sellada\|abierta` | — | 200 `[Capsula]` (nunca incluye el mensaje) |
| `POST /capsulas/{id}/abrir` | — | 200 `{"id","mensaje","abierta_en"}` · 409 `capsula-sellada` con `{"racha": 9, "objetivo": 21}` · 404 |

- La API cifra el mensaje con **AES-256-GCM**: `nonce(12) ‖ cifrado ‖ tag(16)`, con AAD = los 16 bytes del UUID de la cápsula y `llave_version = 1`.
- La **foto nunca se sube**: vive en la carpeta privada de la app y el servidor solo sabe `tiene_foto`. En escritorio y web se sella solo con el mensaje.
- Abrir una cápsula ya abierta devuelve otra vez el mensaje (200). Abrirla otorga el logro `capsula_abierta` (lo hace la base).
- El progreso usa la racha **con protector** (1 falla por semana no la rompe).
- Flujo de crear hábito con cápsula: primero `POST /habitos` y después la pantalla de cápsula con el objetivo preseleccionado (2 pasos).

### 6.10 Administración (`/admin`) · admin · escritorio y web

| Método y ruta | Cuerpo / parámetros | Respuesta |
|---|---|---|
| `GET /admin/usuarios` | `?region=&rol=&suspendido=true&email=&pagina=&por_pagina=` | 200 paginado de `{"id","region","pais","rol","fecha_registro","nombre_mascara","email_mascara","bloqueado","consiente_senales","suspendido","suspendido_en","suspension_motivo"}` |
| `PATCH /admin/usuarios/{id}` (B5) | `{"suspendido": true, "motivo": "Publica spam"}` o `{"suspendido": false}` | 200 el usuario (como en la lista) · 403 `rol-insuficiente` (también al intentar suspenderse a sí mismo o a otro admin) · 404 · 422 (motivo de 3–200) |
| `GET /admin/metricas` (B9) | — | 200 `{"resumen": {"usuarios_activos", "variacion", "cumplimiento_global", "categorias_activas"}, "por_region": [{"region","categoria","usuarios","habitos","racha_promedio"}]}` |
| `GET /admin/categorias` | — | 200 el mismo árbol de `/categorias` con el campo `activa` en categorías y subcategorías (incluye las inactivas) |
| `POST /admin/categorias` (B6) | `{"nombre": "Música"}` | **201** `{"id","nombre","activa": true}` · 409 `nombre-duplicado` · 422 |
| `PATCH /admin/categorias/{id}` (B6) | `{"nombre"?: "…", "activa"?: false}` | 200 · 404 · 409 · 422 |
| `POST /admin/categorias/{id}/subcategorias` | `{"nombre": "Tocar música", "sentido": "aumentar", "unidades": ["min", "canciones"]}` | **201** la subcategoría (sin referencia; las unidades sin conversión) · 404 · 409 `nombre-duplicado` · 422 |
| `PATCH /admin/subcategorias/{id}` | `{"nombre"?: "…", "activa"?: false}` | 200 · 404 · 409 · 422 |
| `PUT /admin/subcategorias/{id}/referencia` | `{"periodo","unidad_base","optimo_desde","optimo_hasta","maximo","piso_bajada","cita","fuentes","url","confianza","nota"}` | 200 la referencia · 422 (rangos incoherentes, `fuentes` sin formato `F##`, `url` sin `https`, unidad base que no es una unidad de factor 1). El panel muestra la cita y obliga a capturar la fuente |
| `GET /admin/recomendaciones` (v1.7) | — | 200 `[HabitoRecomendado]` con `activo` (incluye las inactivas), de la tabla `habito_recomendado` |
| `PUT /admin/recomendaciones/{clave}` (v1.7) | `{"subcategoria_id","nombre","unidad","meta","frecuencia": {…},"momento","porque","fuentes": "F11, F14","activo": true,"orden": 1}` | 200 la recomendación (alta o cambio por `clave`; `activo: false` la oculta) · 422 `unidad-no-permitida` / `validacion` (meta fuera del rango de la unidad, frecuencia incoherente o `fuentes` que no existen) |
| `GET /admin/analitica` (v1.8) | — | 200 toda la analítica (ver abajo) · 503 `analitica-no-disponible` (MongoDB no responde en 2 s o el ETL aún no ha corrido) |
| `GET /admin/analitica/graficas/{codigo}` (v1.11) | `codigo` = `I1`…`I8` | 200 `image/png` (`Cache-Control: private, max-age=60`): la gráfica de Matplotlib del indicador, dibujada por la API con las **mismas clases del ETL** (`kaizen.reportes.graficas`) y los datos del panel; se dibuja una vez por corrida del ETL · 403 `rol-insuficiente` · 404 `no-encontrado` (el ETL no dejó ese indicador) · 422 (código inválido) · 503 `analitica-no-disponible` |
| `GET /admin/cluster` (B7, v1.10) | — | 200 `{"scope","en_linea","total","primario","nodos": [{"nombre","rol": "primario\|sincrona\|replica","estado","timeline","retraso_bytes"}],"consultado_en"}` (de `GET /cluster` de Patroni con el certificado `kaizen-api-patroni`; el primer nodo que responda en 2 s; caché de 10 s; **sin IPs**) · 503 `servicio-no-disponible` si ningún nodo responde (el panel oculta la tarjeta) |

**`GET /admin/analitica` (v1.8).** La API hace `db.panel_admin.find_one({"_id": "actual"}, {"_id": 0})` con el usuario `kaizen_api` y lo devuelve tal cual, con las fechas así: `resumen.dia` y `periodo.desde/hasta` como `"YYYY-MM-DD"` (son días); `generado_en` y `proxima_corrida` como instantes ISO 8601 en UTC. Puede guardarlo en memoria hasta 60 s.

```json
{"generado_en": "2026-11-28T18:20:04Z", "proxima_corrida": "2026-11-28T21:20:04Z", "datos_sinteticos": true,
 "resumen": {"dia": "2026-11-27", "usuarios_registrados": 965, "usuarios_activos": 542, "variacion": -35.3,
             "cumplimiento_global": 47.0, "habitos_activos": 2576, "checkins_7d": 10217, "senales_7d": 2838,
             "capsulas_selladas": 229, "logros_otorgados": 2585,
             "por_region": [{"region": "MX-NORTE", "registrados": 322, "usuarios_activos": 178, "cumplimiento": 49.4}]},
 "indicadores": [{"codigo": "I1", "titulo": "Cumplimiento diario", "pregunta": "¿Cuánto cumplen los usuarios sus hábitos, día a día?",
                  "grafica": "lineas", "origen": "resumen_diario (MongoDB)", "datos_sinteticos": true,
                  "periodo": {"desde": "2026-08-30", "hasta": "2026-11-27"}, "ejes": {"x": "Día", "y": "% de hábitos cumplidos"},
                  "series": [{"etiqueta": "2026-11-27", "valor": 58.9, "semanal": 55.3, "n": 512}],
                  "nota": null, "generado_en": "2026-11-28T18:20:04Z"}],
 "etl": {"version": "0.1.0", "completa": true, "duracion_s": 95.2, "etapas": {"extraer": 2.1},
         "filas": {"registros": 100080}, "escritos": {"resumen_diario": 79415}, "cuarentena": {"duplicado": 0},
         "graficas": ["I1.png"]}}
```

| Indicador | `grafica` | Cada elemento de `series` |
|---|---|---|
| I1 Cumplimiento diario | `lineas` | `{"etiqueta": "2026-11-27", "valor": 58.9, "semanal": 55.3, "n": 512}` (90 días; `semanal` = promedio de 7 días) |
| I2 Rachas por categoría | `boxplot` | `{"etiqueta": "Ejercicio", "min", "q1", "mediana", "q3", "max", "promedio", "n"}` |
| I3 Usuarios activos por región | `barras` | `{"etiqueta": "MX-NORTE", "valor": 265.6, "registrados": 322}` (promedio diario de 7 días) |
| I4 Efecto de la Escalera | `barras_agrupadas` | `{"etiqueta": "Subir · constancia alta", "tipo", "motivo", "antes": 61.2, "despues": 70.4, "n"}` |
| I5 Hábitos, ánimo y energía | `mapa_calor` | `{"etiqueta": "Ejercicio", "variable": "energia", "valor": 0.62, "n"}` (asociación, no causa) |
| I6 Retención con cápsula | `barras_agrupadas` | `{"etiqueta": "30 días", "con_capsula": 86.5, "sin_capsula": 87.9, "n_con_capsula", "n_sin_capsula"}` |
| I7 Metas y evidencia | `barras_apiladas` | `{"etiqueta": "Sueño", "categoria": "Salud", "bajo", "optimo", "alto", "excesivo", "sin_referencia", "n"}` |
| I8 Retención y logros | `barras` | `{"etiqueta": "Con logros", "valor": 82.0, "n"}` |

Todo grupo con menos de 5 usuarios se omite; cuando eso deja una serie vacía o incompleta, `nota` lo explica en palabras (por ejemplo, "Hay 233 ajustes aceptados, pero todavía no cumplen 14 días…"). Las PNG de Matplotlib de los mismos indicadores (para el reporte técnico) quedan en el HomeLab, en `/var/lib/kaizen-homelab/etl/reportes/`.

- **Búsqueda por correo:** solo **exacta**, por HMAC en `directorio_usuarios`. No hay búsqueda parcial.
- **No hay cambio de rol** desde la app: a los administradores los crea el DBA.
- Todo agregado respeta **k ≥ 5** usuarios por grupo.
- BD: `v_usuario_admin` · `CALL sp_admin_suspender_usuario(admin, usuario, suspender, motivo, ip)` · `CALL sp_admin_crear_categoria(admin, nombre, ip, NULL)` · `CALL sp_admin_actualizar_categoria(admin, id, nombre, activa, ip)` · `CALL sp_admin_crear_subcategoria(admin, categoria, nombre, sentido, unidades[], ip, NULL)` · `CALL sp_admin_actualizar_subcategoria(admin, id, nombre, activa, ip)` · `CALL sp_admin_guardar_referencia(admin, subcategoria, periodo, unidad_base, optimo_desde, optimo_hasta, maximo, cita, fuentes, url, confianza, nota, ip, piso)` · `CALL sp_admin_guardar_recomendacion(admin, clave, subcategoria, nombre, unidad, meta, frecuencia_tipo, dias_semana, veces_semana, momento, porque, fuentes, activo, orden, ip, NULL)` · `v_metricas_region` · MongoDB `metricas_globales` y `resumen_diario`. Los procedimientos vuelven a comprobar en la base que quien llama es admin activo (KZ010), y todo queda en la bitácora.

### 6.11 Salud (interno)

| Ruta | Respuesta |
|---|---|
| `GET /salud` | 200 `{"estado": "ok"}` si el proceso está vivo |
| `GET /salud/listo` | 200 si hay conexión al primario; 503 si no |

Nginx no las publica hacia internet. Las consultan Prometheus y la prueba de despliegue.

---

### 6.12 Tareas programadas (no son endpoints)

Corren en **nodo1** con el mismo paquete Python (`python -m kaizen.tareas <tarea>`), con temporizadores de systemd. Se conectan con el rol **`kaizen_tareas`**, que solo puede ejecutar estos 4 procedimientos y no lee ninguna tabla. Su contraseña está en nodo1, en `/etc/kaizen/tareas.env` (`KAIZEN_TAREAS_DB_PASSWORD`). La cadena de conexión es la misma de la API, con `user=kaizen_tareas`.

| Tarea | Cuándo (UTC) | Qué llama |
|---|---|---|
| `escalera` | Diario 08:00 | `CALL sp_generar_sugerencias(NULL, current_date, NULL)` → número de sugerencias creadas |
| `limpieza` | Diario 08:30 | `CALL sp_limpiar_expirados(NULL, NULL)` → sesiones y tokens de recuperación borrados |
| `particiones` | Día 25 de cada mes | `CALL sp_crear_particion_bitacora(<primer día del mes siguiente>)` (ya existen hasta jun-2027) |
| `verificar-rachas` | Domingos 09:00 | `CALL sp_reconstruir_rachas(NULL, NULL)` → debe dar 0 (si no, avisar: un trigger falló) |
| `logros` | Lunes 08:15 | `CALL sp_otorgar_logros_semanales(current_date, NULL)` → logros `semana_oms` y `ritmo_ideal` de la semana ISO anterior (idempotente) |

**ETL de analítica (v1.8):** no corre en nodo1 sino en el **HomeLab**, en el contenedor `kaizen-etl` (`python -m kaizen.etl`), con el temporizador `kaizen-etl.timer`: **5 minutos después de encenderlo y luego cada 3 horas**. Lee una réplica con `kaizen_etl` y escribe MongoDB (`resumen_diario`, `metricas_globales`, `perspectivas_semanales`, `referencias`, `indicadores`, `panel_admin`, `etl_control`). Una vez al día recalcula todo el historial; las demás corridas, solo los últimos 3 días y las 2 semanas más recientes del Laboratorio.

La tarea `escalera` ahora también propone bajar las metas excesivas desde el primer día y respeta 7 días tras un "Mantener".

### 6.13 Logros (`/logros`) · usuario

#### `GET /logros`
```json
[{"clave": "habito_formado", "nombre": "Hábito formado",
  "descripcion": "Llega a 66 días seguidos: la mediana científica para formar un hábito",
  "icono": "workspace_premium", "tipo": "racha", "objetivo": 66, "progreso": 59,
  "obtenido": false, "obtenido_en": null, "habito": null,
  "porque": "Mediana de los estudios que midieron la formación de hábitos (no 21 días)", "fuentes": "F01, F02"}]
```
- Los 10 logros del catálogo, en su `orden`, obtenidos o no. `progreso` va de 0 a `objetivo` (los de racha usan la mejor racha del usuario; los demás, 0 o 1). `habito` es `{"id","nombre"}` del hábito con el que se obtuvo, o `null`.
- Los otorga **la base**: triggers al subir la racha (7, 30, 66, 100 y `racha_salvada` cuando actúa el protector), al aceptar una subida (`primer_micro_paso`), al abrir una cápsula (`capsula_abierta`) y al escribir la primera intención (`plan_si_entonces`); la tarea semanal da `semana_oms` y `ritmo_ideal`. La API solo los lee. Cada logro se obtiene una sola vez.
- La app detecta los nuevos comparando con su copia local y muestra la celebración.
- BD: `SELECT * FROM fn_logros_usuario(region, usuario)` (respeta la RLS de `logro_usuario`).

### 6.14 Fuentes (`/fuentes`) · usuario (v1.7)

#### `GET /fuentes`
```json
[{"clave": "F01", "tema": "formacion",
  "referencia": "Lally, P., van Jaarsveld, C. H. M., Potts, H. W. W. y Wardle, J. (2010). How are habits formed: …",
  "enlace": "10.1002/ejsp.674 · nota de UCL: https://www.ucl.ac.uk/news/2009/aug/how-long-does-it-take-form-habit",
  "dato": "Llegar al 95 % de la automaticidad tomó de 18 a 254 días; …",
  "verificada": "Sí: …", "confianza": "Media (96 participantes, automaticidad autorreportada)"}]
```
- Las 53 fuentes de `12_investigacion_cientifica/fuentes.md`, en orden de clave. `tema`: `formacion`, `actividad`, `salud`, `educacion`, `bienestar`, `color` o `notificaciones`.
- Alimenta la sección **"Acerca de Kaizen"** de la app, que explica en qué se basan las recomendaciones. Las claves `F##` que traen `referencia.fuentes`, los logros y las recomendaciones apuntan aquí.
- La app la guarda en su base local (cambia muy rara vez).
- BD: `fuente_cientifica` (SELECT).

## 7. Resumen: endpoint → objeto de la base

| Endpoint | PostgreSQL (`kaizen`) | Permiso de `kaizen_api` |
|---|---|---|
| `/auth/registro` | `sp_registrar_usuario`, `sesion` | EXECUTE, INSERT |
| `/auth/login`, `/auth/renovar`, `/auth/salir` | `directorio_usuarios`, `usuario`, `sesion` (+ trigger de cuenta suspendida) | SELECT, UPDATE de columnas, INSERT |
| `/auth/recuperar`, `/auth/restablecer` | `sp_solicitar_recuperacion`, `sp_restablecer_contrasena` (tabla `recuperacion_contrasena` sin acceso directo) | EXECUTE |
| `/cuenta*` | `usuario`, `sp_retirar_consentimiento_senales`, `sp_eliminar_cuenta` | SELECT, UPDATE de columnas, EXECUTE |
| `/categorias` | `categoria`, `subcategoria`, `unidad_subcategoria`, `referencia_cientifica` | SELECT |
| `/habitos*` | `habito`, `v_racha_vigente`, `v_habito_evidencia`, `nivel_habito`, `sugerencia_ajuste`, `fn_evaluar_meta`, `v_habito_recomendado`, `fn_dias_protegidos`, `sp_cambiar_meta` y `sp_eliminar_habito` (v1.9) | SELECT, INSERT y UPDATE de columnas (INSERT de `recomendacion_id`; v1.9: UPDATE de la frecuencia), EXECUTE |
| `/fuentes` | `fuente_cientifica` | SELECT |
| `/logros` | `fn_logros_usuario` (`logro`, `logro_usuario`) | EXECUTE, SELECT |
| `/registros*`, `DELETE /habitos/{id}/registros/{id}` | `sp_registrar_checkin`, `sp_deshacer_checkin` (v1.9) | EXECUTE |
| `/escalera*` | `sugerencia_ajuste`, `sp_responder_sugerencia` | SELECT, EXECUTE |
| `/progreso` | `registro`, `fn_cumplimiento`, `fn_dia_programado` | SELECT, EXECUTE |
| `/senales` | `senal_diaria` | SELECT, INSERT, UPDATE (animo, energia) |
| `/capsulas*` | `capsula` (sin `mensaje_cifrado`), `sp_abrir_capsula`, `fn_rachas` | SELECT de columnas, INSERT, EXECUTE |
| `/admin/*` | `v_usuario_admin`, `v_metricas_region` (ahora con `categoria_clave`), `sp_admin_*` | SELECT, EXECUTE |
| `/admin/analitica`, `/laboratorio/perspectivas` | MongoDB `panel_admin` y `perspectivas_semanales` (usuario `kaizen_api`, solo lectura) | `read` en `kaizen_analitica` |

En **cada** transacción con usuario autenticado, la API hace primero `SELECT set_config('kaizen.usuario_id', '<sub>', true)`. Sin eso, la RLS devuelve 0 filas.

## 8. Reglas para la app (resumen)

1. Nunca manda `usuario_id`, `region` ni `rol`: salen del token.
2. Genera el `id` (UUID v4) de cada check-in **antes** de guardarlo en su base local. Así el reenvío es idempotente. En la cola guarda la **fecha local original**; nunca la cambia por la del día en que se sincroniza.
3. Reintenta solo lecturas y check-ins, ante 503 o errores de red. Nunca reintenta registro, login, restablecer ni operaciones de admin.
4. **Editar (v1.9):** meta y frecuencia se pueden cambiar en todos los hábitos; categoría, subcategoría y unidad solo en los personalizados (en los recomendados se muestran de solo lectura). **Desmarcar** un check-in usa `DELETE …/registros/{id}`, nunca `cumplido: false`. **Eliminar** reemplaza a archivar.
5. No guarda el mensaje de la cápsula en claro ni los tokens en su base local.
6. En web: el token de renovación vive solo en memoria y la caché local se borra al cerrar sesión.
7. Para "¿Olvidaste tu contraseña?" usa `/auth/recuperar` y muestra siempre el mismo mensaje.
8. Manda `X-Zona-Horaria` (zona IANA del dispositivo) en **todas** las peticiones (§1.1). Antes de agregar `flutter_timezone`, verificarlo en pub.dev como cualquier otro paquete.
9. **No inventa rangos:** los toma de `/categorias` (o de su copia local). Muestra lo recomendado y la medición; **la fuente solo en el detalle del hábito** y en "Acerca de Kaizen" (v1.7).
10. En Hoy muestra primero los **pendientes por prioridad** y manda los hechos al final ("Hechos hoy").
11. Las notificaciones son **locales** (no hay *push* del servidor) y siguen las reglas de `06_notificaciones.md`.

## 9. Pendiente

Ya resuelto: el servicio de la API y los temporizadores de las tareas en nodo1 (28-nov), el correo real con
`KAIZEN_SMTP_*` (29-nov) y la app web en Nginx con su CSP propia (29-nov; `infraestructura/19_web_nodo1/`).

| Tema | Qué falta | Quién |
|---|---|---|
| `GET /admin/cluster` (B7) | Programar el endpoint (el certificado ya está en nodo1 desde el 29-nov) | Jesús |
| `openapi.json` | Generarlo desde FastAPI y comprobar que coincida con este contrato | Jesús |
