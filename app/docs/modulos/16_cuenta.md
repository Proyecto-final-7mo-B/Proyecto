# Paso 16 · Cuenta: Perfil y Privacidad (derechos ARCO)

**Estado:** terminado · **Fecha:** 30-nov-2026 · **Contrato:** v1.10 (§2.3 y §6.2, sin cambios) · **IA:** asistido (Claude), revisado por Samuel Rizo

Las pantallas de **Perfil** (`/perfil`; **Perfil** en la barra del teléfono, el avatar del riel en escritorio y el de
la barra superior en web) y **Privacidad** (`/perfil/privacidad`). Antes eran provisionales. No hay bosquejo de estas
pantallas: siguen el sistema de diseño del Paso 2, como Logros y Mis avisos. Va encima del Paso 15.

## Perfil

- **Resumen:** avatar, nombre, correo, país, región ("MX Norte"), "Administrador" si aplica y "En Kaizen desde el 28 de
  julio de 2026".
- **Tu nombre:** se cambia aquí (1–80 caracteres, recortado). "Guardar nombre" solo se habilita si el nombre es válido
  y distinto del actual. Al guardarlo, el riel y el avatar lo toman de inmediato, y queda en el usuario guardado
  (al abrir la app sin red se ve el nuevo).
- **Correo y país no se cambian desde la app.** El país define la región, que es el fragmento de la base donde viven
  los datos, y la base impide moverla (KZ006). La pantalla lo explica; si hace falta, lo atiende el administrador.
- **Seguridad · Cambiar contraseña:** un diálogo con la actual, la nueva (18–128 caracteres, distinta del correo:
  contrato §2.3) y su confirmación.
  - Si la actual no es correcta (401), el error sale junto a ese campo; si la API rechaza la nueva (422, por ejemplo
    por ser común), junto a la nueva. Lo demás (bloqueo, sin red), abajo del diálogo.
  - Al cambiarla, la API cierra las **demás** sesiones; la de este dispositivo sigue (§6.2). El aviso lo dice.
- **Más:** Privacidad y tus datos, Mis avisos (solo en el teléfono: en escritorio y web no hay avisos), Logros y
  Acerca de Kaizen.
- **Cerrar sesión.** En web, la nota "tu sesión dura mientras la pestaña esté abierta" (el token de renovación vive
  solo en memoria).

## Privacidad (derechos ARCO)

- **Aviso de privacidad:** el mismo texto que se acepta al registrarse.
- **Tus derechos ARCO** (LFPDPPP) y cómo se ejerce cada uno en la app:

| Derecho | En la app | Endpoint |
|---|---|---|
| **Acceso** | "Descargar mis datos": un JSON con cuenta, hábitos, check-ins, niveles, sugerencias, señales y cápsulas (de las selladas, sin el mensaje) | `GET /cuenta/datos` |
| **Rectificación** | El nombre, en Perfil ("Ir a mi perfil") | `PATCH /cuenta` |
| **Cancelación** | "Eliminar mi cuenta", al final de la página | `DELETE /cuenta` |
| **Oposición** | El interruptor de la señal del día: retirarlo borra las señales | `PUT /cuenta/consentimientos` |

- **Descargar mis datos.** El archivo se llama `kaizen-mis-datos.json`, como el `Content-Disposition` de la API, y va
  con sangría para que se pueda leer al abrirlo. Cómo se entrega:

| Plataforma | Cómo |
|---|---|
| Android, iOS, Windows, macOS | La hoja de compartir del sistema (`share_plus`): guardarlo, mandarlo por correo… |
| Web | El menú de compartir del navegador o, si no tiene (Chrome de escritorio), la **descarga** |
| Linux | `share_plus` no comparte archivos en Linux: se guarda en **Descargas** y el aviso dice la ruta. Si ya existe, se agrega " (2)" para no sobrescribir |

- **Señal del día:** el interruptor muestra "Activa desde el …" o "Desactivada".
  - **Retirarla** pide confirmación ("se borran todas tus señales… tus hábitos y rachas no cambian") y luego dice
    cuántas se borraron ("Se borraron N señales").
  - **Activarla** usa el mismo diálogo de consentimiento del Laboratorio (Paso 13).
- **Eliminar la cuenta**, en una tarjeta roja al final:
  1. Primera confirmación: qué se borra (hábitos, check-ins, rachas, niveles, señales, cápsulas y logros) y que no se
     puede deshacer; sugiere descargar antes los datos.
  2. Segunda: la **contraseña** y la casilla "Entiendo que se borra todo y no se puede deshacer". El botón rojo
     "Eliminar para siempre" solo se habilita con las dos. Con la contraseña incorrecta (401) el diálogo sigue abierto.
  3. Al borrarse: el aviso "Tu cuenta se eliminó…" y se cierra la sesión **solo en el dispositivo**
     (`ServicioSesion.cuentaEliminada`): se borran los tokens y la base local, y no se llama a `/auth/salir` ni se
     envía la cola, porque la cuenta ya no existe en el servidor. La app vuelve a la entrada.

## Decisiones y por qué

| Decisión | Por qué |
|---|---|
| Dos confirmaciones y la contraseña para eliminar | Es irreversible (`sp_eliminar_cuenta` borra en cascada). La API pide la contraseña (§6.2); la casilla evita borrar con un toque por error |
| La sesión del dispositivo se cierra **después** de cerrar el diálogo | Si se cerrara dentro del ViewModel, el router saltaría a `/login` con el diálogo todavía abierto y el aviso se perdía (lo encontró la prueba de integración en Linux) |
| Exportar con la hoja de compartir y no a una carpeta fija | En el teléfono la app no puede escribir en Descargas sin permisos extra; compartir deja que la persona elija dónde guardarlo. En Linux, que no tiene hoja de compartir archivos, sí se guarda en Descargas |
| Mis avisos solo en el teléfono | En escritorio y web no se programan avisos (Paso 10) |
| Sin cambiar correo ni país | La región es la clave de fragmentación; moverla es trabajo del administrador (contrato §6.2, KZ006) |

## Datos

- `GET /cuenta`, `PATCH /cuenta`, `PUT /cuenta/contrasena`, `PUT /cuenta/consentimientos`, `GET /cuenta/datos` y
  `DELETE /cuenta` (§6.2). El repositorio (`CuentaRepository`, `_api` y `_fake`) ya existía desde el Paso 4; este paso
  solo agrega las pantallas.
- **Contra la API de Angel** (PR #72, en `main` desde el 30-nov): los campos coinciden con la app (nombre 1–80,
  `actual` y `nueva`, `senales` estricto, `contrasena` para eliminar, 204 sin cuerpo y el `Content-Disposition`).
- **Registro, recuperar y restablecer** (Paso 5) ya coinciden con la API (PR #67): no cambió nada.
- **Sin copia local:** son datos de la cuenta que deben estar al día; sin red, la pantalla muestra el error con
  "Reintentar".

## Archivos

| Archivo | Qué |
|---|---|
| `ui/cuenta/view_models/perfil_viewmodel.dart` | Cargar la cuenta, país y región en palabras, guardar el nombre, cambiar la contraseña |
| `ui/cuenta/view_models/privacidad_viewmodel.dart` | Consentimiento, exportar (el JSON con sangría) y eliminar en el servidor |
| `ui/cuenta/widgets/pantalla_perfil.dart` | Perfil |
| `ui/cuenta/widgets/pantalla_privacidad.dart` | Privacidad (ARCO) |
| `ui/cuenta/widgets/dialogo_contrasena.dart` | Cambiar contraseña, con los errores en su campo |
| `ui/cuenta/widgets/dialogo_eliminar_cuenta.dart` | Segunda confirmación: contraseña y casilla |
| `data/services/exportar/servicio_exportar.dart` | Interfaz, resultados (compartida, guardada, cancelada, fallida) y la versión en memoria para pruebas |
| `data/services/exportar/servicio_exportar_compartir.dart` | `share_plus` (teléfono, Windows, macOS y web con descarga) |
| `data/services/exportar/exportar_plataforma*.dart` | Cuál usar en cada plataforma; en Linux, guardar en Descargas |
| `data/services/servicio_sesion.dart` | `nombreCambiado` y `cuentaEliminada` |
| `data/services/gestor_tokens.dart` | `cambiarNombreGuardado` |
| `config/dependencias.dart` | El exportador (21 proveedores) |
| `routing/router.dart`, `ui/provisional/pantallas_provisionales.dart` | Rutas reales; se quitan los botones provisionales de Perfil |
| `l10n/app_es.arb` | 65 textos nuevos |

## Pruebas

| Tipo | Archivo | Cuántas |
|---|---|---|
| Unitarias | `test/unit/cuenta/cuenta_viewmodels_test.dart` | 17 |
| Widget | `test/widget/cuenta/cuenta_test.dart` | 12 |
| Golden | `test/golden/cuenta_golden_test.dart` | 3 (`perfil_movil`, `perfil_escritorio`, `privacidad_web`) |
| Integración | `integration_test/cuenta_test.dart` | 1 |
| Ajustes | `dependencias_almacen_test` (21 proveedores), `navegacion_test`, `logros_test`, `notificaciones_test` y las integraciones `auth`, `navegacion` y `notificaciones` | Llegan a "Cerrar sesión", Logros y Mis avisos en el Perfil real |

- **`cuenta_viewmodels_test` (17):**
  - Perfil: la cuenta de Daniela con "México" y "MX Norte"; sin catálogo, el código; sin red, el error;
    `puedeGuardarNombre` (igual, con espacios, vacío, 81); guardar recorta y avisa a la sesión; el 422 no avisa;
    contraseña: 401, 422 (corta) y la nueva sirve para entrar y la vieja ya no.
  - Privacidad: el consentimiento; retirar borra las señales y dice cuántas, y activarlo de nuevo no borra nada; el
    JSON (nombre, tipo, sangría, las 7 secciones, nunca la contraseña); cancelada y fallida; sin red no entrega nada;
    eliminar con la contraseña incorrecta no borra y con la correcta borra todo.
  - Sesión: el nombre nuevo en el riel y en el usuario guardado; cuenta eliminada borra tokens y base local sin
    llamar al servidor.
  - Linux: guarda en la carpeta, " (2)" si ya existe, y sin carpeta no truena.
- **`cuenta_test` (12, widget):** el resumen en el teléfono y "Mis avisos"; guardar el nombre (botón habilitado solo
  al cambiarlo, el riel con el nombre nuevo); nombre vacío; el diálogo de contraseña (no coinciden, actual incorrecta,
  cambiada); escritorio sin "Mis avisos"; la nota de web; el admin; Privacidad con los 4 derechos y la señal activa;
  descargar (compartida, guardada en Linux, fallida); retirar y volver a activar la señal (y cancelar no cambia nada);
  eliminar con las dos confirmaciones (botón deshabilitado sin contraseña o sin casilla, contraseña incorrecta, al
  final la entrada con el aviso); "Ir a mi perfil".
- **`integration_test/cuenta_test.dart` (1):** entrar → cambiar el nombre → cambiar la contraseña → descargar los
  datos (el JSON ya trae el nombre nuevo) → retirar el consentimiento → eliminar la cuenta con la contraseña nueva →
  la entrada → ya no se puede entrar con esa cuenta.

**Resultado:**
- **Pruebas:** 850 de 850 en verde (799 sin goldens; +32), más las 13 de integración en Linux.
- **`flutter analyze`:** sin avisos.
- **Cobertura:** 97.2 % sin el código generado ni los datos de demo; ViewModels, 98.7 %; el módulo de cuenta y la
  exportación, 94.8 % (los dos ViewModels al 100 %). Sin probar: la llamada a la hoja de compartir del sistema, que
  solo existe en el dispositivo (como la cámara del Paso 14).

## Cómo probarlo

Con `flutter run -d linux --dart-define=KAIZEN_FUENTE=fake`, como Daniela (`KaizenDemo2026!`):

1. **Perfil** (el avatar abajo del riel): cambia el nombre a "Dani" y mira el riel.
2. **Cambiar contraseña:** prueba con la actual mal, luego bien (la nueva de 18 o más).
3. **Privacidad → Descargar mis datos:** en Linux queda en `~/Descargas/kaizen-mis-datos.json`; ábrelo.
4. **Señal del día:** retírala (dice cuántas señales se borraron) y vuélvela a activar; el Laboratorio lo refleja.
5. **Eliminar mi cuenta** (con los *fakes* no pasa nada real): las dos confirmaciones, y al final la entrada.

En el teléfono (APK), "Descargar mis datos" abre la hoja de compartir de Android.
