# App web de Kaizen en nodo1

## Qué hace

Publica la app Flutter compilada para web en `https://proyecto-kaizen.northcentralus.cloudapp.azure.com/`, con el
mismo Nginx que ya hacía de proxy de la API. El navegador descarga la app desde la raíz del sitio y la app llama a la
API en `/api/v1` del **mismo dominio**, así que no hace falta CORS. Publicada el 29-nov-2026.

```
Navegador ──HTTPS 443──▶ Nginx (nodo1)
                          ├── /            → /var/www/kaizen-web/actual (archivos de la app, CSP de la app)
                          ├── /api/…       → API 127.0.0.1:8000 (igual que antes, CSP default-src 'none')
                          └── /salud       → Nginx
```

## Cómo está desplegado

| Pieza | Dónde (nodo1) | En este repositorio |
|---|---|---|
| Archivos de la app | `/var/www/kaizen-web/releases/<versión>/` (root, 755/644: Nginx solo lee) | Salen de `flutter build web` en `app/` |
| Versión activa | `/var/www/kaizen-web/actual` → `releases/<versión>`; `VERSION` con la versión y la fecha | — |
| Bloque de Nginx de la app | `/etc/nginx/kaizen-web.conf`, incluido en el `server` de 443 en lugar del 404 de antes | [`kaizen-web.conf`](kaizen-web.conf) |
| Cabeceras de la app | `/etc/nginx/kaizen-web-cabeceras.conf` | [`kaizen-web-cabeceras.conf`](kaizen-web-cabeceras.conf) |
| Instalador (en nodo1) | Se copia a `/tmp` y se corre con sudo | [`instalar_web.sh`](instalar_web.sh) |
| Publicar (desde la laptop) | Compila, empaqueta, sube e instala | [`publicar_web.sh`](publicar_web.sh) |
| Copia del sitio antes del cambio | `/etc/nginx/kaizen.antes-web-20261129` | — |

**Publicada el 29-nov-2026:** `2784d17-local-202611291552`. Es la copia local de Jael: `main` más los Pasos 14, 13a y
15, que aún no tienen commit. Cuando Samuel los suba, se vuelve a publicar desde `main`.

## Decisiones y por qué

| Decisión | Por qué |
|---|---|
| La app en la **raíz** del mismo dominio que la API | Sin CORS ni *preflight*; un solo certificado; la CSP puede ser `connect-src 'self'` |
| **CSP propia de la app**: `default-src 'self'`, `script-src 'self' 'wasm-unsafe-eval'`, `style-src 'self' 'unsafe-inline'`, `img-src 'self' data: blob:`, `font-src 'self' data:`, `worker-src 'self' blob:`, `connect-src 'self'`, `object-src 'none'`, `frame-ancestors 'none'` | La CSP del sitio (`default-src 'none'`) es la correcta para la API, pero no deja cargar una página. Ver el detalle abajo |
| **Se repiten** HSTS, `nosniff`, `X-Frame-Options`, `Referrer-Policy` y `Permissions-Policy` en `kaizen-web-cabeceras.conf` | En Nginx, un `add_header` dentro de un `location` anula todos los del `server`: si no se repiten, la app saldría sin HSTS |
| **COOP `same-origin` + COEP `require-corp` + CORP `same-origin`** | Aíslan la página (`crossOriginIsolated`). Así la base local de la app (drift sobre SQLite en WebAssembly) usa **OPFS**, más rápida que IndexedDB, y ninguna otra página puede abrirla en una ventana ni cargar sus archivos |
| `flutter build web --no-web-resources-cdn` | Por omisión Flutter descarga CanvasKit de `gstatic.com`; así sale del mismo dominio y la CSP no tiene que permitir terceros |
| `try_files $uri $uri/ /index.html` | Las rutas de la app (`/hoy`, `/progreso`, `/restablecer?token=…`) no son archivos: Nginx responde `index.html` y la app abre la pantalla. Recargar en cualquier pantalla funciona |
| **Direcciones sin `#`** (`usePathUrlStrategy()` en `app/lib/main.dart`) | Antes la app web usaba `/#/hoy`. El correo de recuperación (PR #67) manda `…/restablecer?token=…`: con `#` la app habría abierto el login y perdido el token |
| `Cache-Control: no-cache` en todo | Flutter no pone huella en los nombres (`main.dart.js` se llama igual en cada versión). Con `no-cache` el navegador **revalida** con ETag: recibe 304 si no cambió (no se descarga de nuevo) y la versión nueva en cuanto se publica |
| gzip para JS, WebAssembly, JSON y CSS | `main.dart.js` baja de ~4 MB a 1.3 MB y CanvasKit a 2.9 MB |
| Una carpeta por versión y un enlace `actual` que se cambia de golpe | Nunca se sirve una versión a medio copiar; regresar a la anterior es cambiar el enlace. Se guardan las 3 más recientes |
| `Permissions-Policy: camera=()` se queda | En web no hay cámara para la cápsula (la app lo avisa) |

**Por qué cada parte de la CSP:**
- **`'wasm-unsafe-eval'`:** CanvasKit (el motor de dibujo de Flutter) y SQLite son WebAssembly. Esta directiva
  permite compilar WebAssembly **sin** permitir `eval` de JavaScript.
- **`'unsafe-inline'` en estilos:** Flutter crea estilos en la página.
- **`data:` y `blob:`:** imágenes y fuentes que Flutter genera en memoria.
- **`worker-src`:** el *worker* de la base local (`drift_worker.js`).

**Lo que no se permitió, a propósito:** `fonts.gstatic.com`. Flutter lo usa solo para descargar fuentes de
caracteres que no trae la app (por ejemplo, emojis). Con la CSP estricta un emoji puede verse como un cuadrito, pero
la app no se comunica con Google.

## Operación

```bash
# Publicar (desde la laptop, en repositorio_git/): compila, sube e instala. La versión es el commit
# (con "-local-<fecha>" si app/ tiene cambios sin commit).
bash infraestructura/19_web_nodo1/publicar_web.sh

# En nodo1
cat /var/www/kaizen-web/VERSION
ls -l /var/www/kaizen-web/releases/
sudo ln -sfn releases/<otra> /var/www/kaizen-web/actual     # regresar a otra versión (no hace falta recargar Nginx)
sudo nginx -t && sudo systemctl reload nginx                  # solo si se cambian los .conf
```

## Cómo comprobarlo (29-nov-2026)

| Prueba | Resultado |
|---|---|
| `curl -sI https://…/` | 200 `text/html`, la CSP de la app, HSTS y las demás cabeceras, COOP/COEP/CORP, `Cache-Control: no-cache` |
| `/hoy` y `/restablecer?token=x` | 200 `index.html` (la app decide la pantalla) |
| `flutter_bootstrap.js`, `main.dart.js`, `canvaskit.wasm`, `sqlite3.wasm`, `drift_worker.js` | 200 con `content-encoding: gzip` y su tipo correcto (`application/wasm`, `application/javascript`) |
| Revalidar `main.dart.js` con `If-None-Match` | 304 |
| `/api/v1/salud` | Igual que antes, con su CSP `default-src 'none'` |
| Chrome: abrir la raíz | Carga el login en `/login?desde=/hoy` (direcciones sin `#`). Consola sin errores ni bloqueos de la CSP. La base local usa OPFS (`opfsLocks`) |
| Chrome: `crossOriginIsolated` y `fetch('/api/v1/salud')` desde la página | `true` y `{"estado":"ok"}` |
| Chrome: el enlace del correo, `/restablecer?token=…` | Abre "Restablecer contraseña" directamente |
| Bitácoras de Nginx durante la prueba | Solo 200 y 304, más el 401 y el 405 de pruebas a propósito; ningún error |

El inicio de sesión en el navegador lo prueba Jael con la cuenta demo. Claude no escribe contraseñas en sitios de
producción; la API ya se probó entera por HTTPS en `18_api_nodo1`.

## Pendiente

- **Volver a publicar desde `main`** cuando Samuel suba los Pasos 14, 13a y 15 (`publicar_web.sh` desde `main`
  limpio).
- **Sesión en web:** el navegador no tiene almacenamiento seguro; al cerrar la pestaña hay que volver a entrar (diseño
  §7).
