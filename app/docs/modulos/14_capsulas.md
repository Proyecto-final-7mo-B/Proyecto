# Paso 14 · Cápsula Kaizen

**Estado:** terminado · **Fecha:** 28-nov-2026 · **Contrato:** v1.9 (§6.9, sin cambios) · **IA:** asistido (Claude), revisado por Samuel Rizo

La pantalla del bosquejo 08 (`/capsulas`; en el teléfono, en el menú lateral ☰). Es la función F3 de Kaizen: un
mensaje para el yo futuro que se sella y solo se abre al llegar a una racha de **7, 30 o 66 días** en ese hábito.

- **Nueva cápsula:**
  - **Hábito:** chips con los hábitos activos (prioridad alta primero). En el teléfono, una tarjeta azul muestra el
    hábito elegido, su racha actual y "Se abre en N días".
  - **Tu mensaje:** de 1 a **500 caracteres**, con el contador "57 de 500 caracteres". Se cuentan como los ve una
    persona: un emoji o una "ñ" es uno. Lo que pasa de 500 (al pegar un texto) se recorta.
  - **Foto (solo en el teléfono):** **Cámara** o **Galería**. Se ve en miniatura con **Quitar foto**.
  - **Se abre al llegar a:** 7, 30 o 66 días (30 por omisión). La nota "La racha se cuenta desde el día que la
    sellas" explica por qué empieza en 0.
  - **Sellar cápsula:** avisa "Cápsula sellada. Se abre cuando llegues a N días de racha.", limpia el formulario y la
    cápsula aparece en la lista.
- **Mis cápsulas**, en este orden:
  1. las que ya se pueden abrir: ⚡ "Lista: 7 días alcanzados" y el botón naranja **Abrir**;
  2. las selladas, la que menos le falta primero: ⌛ "2 de 7 días" y su barra. Al tocarlas, la API responde si ya se
     puede; si no, avisa "Racha 2 de 7" (409 `capsula-sellada`);
  3. las abiertas: "Abierta el 25 de noviembre" y **Leer**.
- **Cápsula abierta:** una tarjeta azul con "Abierta · Tomar agua · racha de 7 días", el mensaje, la foto (si está en
  este teléfono) y "Escrita el 3 de noviembre". Abrirla otra vez muestra el mismo mensaje. La base
  otorga el logro "Cápsula abierta".
- **Después de crear un hábito con cápsula** (formulario o recomendados), se abre `/capsulas/nueva?habito=…&objetivo=30`:
  - el hábito y el objetivo ya vienen elegidos y no hay selector;
  - el encabezado dice "‹ Nueva cápsula" con **el nombre del hábito** debajo. Antes, la pantalla provisional mostraba
    el id (revisión de Jael del 28-nov);
  - un objetivo inválido en la dirección (21) se ignora y queda 30;
  - si el hábito ya no está activo, la pantalla lo dice.
- **Estados:** cargando, error con Reintentar, cuenta sin hábitos ("Crea un hábito para sellar una cápsula") y sin
  cápsulas ("Aún no tienes cápsulas").
- En el teléfono va todo en una columna. En escritorio y web, el formulario a la izquierda, la lista a la derecha y la
  cápsula abierta abajo, como en el bosquejo.

**Cambios respecto al bosquejo:**
- El objetivo de 21 días pasó a **30** (contrato v1.7). También se corrigió en el validador de la app, que todavía
  aceptaba 21.
- El aviso de escritorio dice "desde el teléfono" en lugar de "desde Android": la foto también está preparada para iOS.

## Recurso del dispositivo: cámara y galería (IV.c.4)

| Plataforma | Qué hace | Por qué |
|---|---|---|
| Android | Cámara y galería con `image_picker`; el permiso de cámara con `permission_handler`. La galería usa el selector de fotos del sistema, que no pide permiso | Es la plataforma principal de la app y donde se toman las fotos |
| iOS | Igual, con permiso de cámara y de fotos (`NSCameraUsageDescription` y `NSPhotoLibraryUsageDescription` ya están en `Info.plist`) | Preparada; no se compila porque el equipo no tiene Mac |
| Escritorio y web | Se sella solo con el mensaje; un aviso ámbar lo explica | Una laptop rara vez tiene la foto del momento, y en web la foto no podría quedarse en una carpeta privada del dispositivo |

**El permiso se pide en contexto.** Al tocar **Cámara** o **Galería** primero se explica para qué es ("¿Usar la
cámara? … La foto se guarda en tu teléfono y nunca se sube al servidor") y solo con **Continuar** se pide al sistema.
Si el usuario lo niega, se avisa que puede sellar solo con el mensaje. Si lo niega para siempre, ya no se pide: un
diálogo ofrece **Abrir ajustes**.

**La foto nunca se sube.** La API solo recibe `tiene_foto` (contrato §6.9):
1. La foto se copia a la carpeta privada de la app (`<soporte de la app>/capsulas/`), reducida a 1600 px, sin
   ubicación ni datos de la cámara (`requestFullMetadata: false`). No entra en la galería del teléfono.
2. Mientras no se sella, se llama `pendiente-<uuid>.jpg`. Si se quita o se sale de la pantalla sin sellar, se borra.
3. Al sellar, toma el id de la cápsula (`<id>.jpg`) y su ruta se guarda en la tabla local `capsulas`.
4. Al cerrar sesión se borra la base local, pero la foto se queda en la carpeta privada, que ninguna otra app puede
   leer. Al volver a entrar se encuentra por el id de la cápsula.
5. **Sin respaldo automático de Android** (`android:allowBackup="false"` en `AndroidManifest.xml`): si no, Android
   copiaría la carpeta privada (fotos y base local) al respaldo de Google Drive del usuario. Si se desinstala la app o
   se cambia de teléfono, la foto se pierde; el mensaje no, porque está en el servidor.

Al agregar la foto, el aviso solo dice "Foto agregada."; la explicación de dónde se guarda va en el diálogo del permiso.

## Respaldo científico

Documento 01 de la investigación científica del proyecto ("Formación de hábitos"):
- **7, 30 y 66 días** (antes 7, 21 y 66). El 21 no tiene sustento.
- 7 es el primer hito con datos de retención (F47) y 30 es un mes.
- 66 es la mediana del tiempo para formar un hábito (F01, F02).

El progreso usa la racha **con protector**: un día fallado por semana no la rompe (F01: fallar una vez no afectó la
formación del hábito).

## Datos

- `GET /capsulas` (contrato §6.9): la lista completa; nunca trae el mensaje.
- `POST /capsulas {"habito_id", "mensaje", "racha_objetivo", "tiene_foto"}`. La API cifra el mensaje (AES-256-GCM).
- `POST /capsulas/{id}/abrir`: devuelve el mensaje, o 409 `capsula-sellada` con `racha` y `objetivo`.
- `GET /habitos` para elegir el hábito.
- **Copia local** (`CapsulasRepositoryLocal`, capa del Paso 8):
  - **La lista:** se guarda como JSON en `marcas` (sin mensaje) y sin red se ve la copia, filtrada por estado.
  - **Sellar y abrir exigen servidor:** el mensaje solo existe cifrado en la base y nunca se guarda en el teléfono
    (diseño §7), así que no se encolan.
  - **Al sellar o abrir:** se actualiza la copia sin volver a pedir la lista.
- **`CapsulasRepository`:**
  - `crear(nueva, {rutaFoto})`: la capa local mueve la foto y guarda su ruta; la API y el *fake* ignoran la ruta;
  - `foto(id)`: método nuevo; la API y el *fake* devuelven `null`.
- **`ServicioFotos`** (nuevo, en `Dependencias` y como `Provider`):
  - `ServicioFotosDispositivo` en Android e iOS;
  - `ServicioFotosEnMemoria` en escritorio, web y pruebas. En las pruebas simula los permisos: por pedir, concedido,
    negado y negado para siempre;
  - `fotos_plataforma.dart` elige el servicio con una importación condicional, porque en web no hay `dart:io`.
- **Validadores:**
  - `Validadores.rachaObjetivo` usa `Limites.rachasObjetivo` (7, 30, 66). El *fake* responde 422 con 21.
  - `Validadores.mensajeCapsula`: de 1 a 500 caracteres (`Limites.mensajeCapsulaMaxCaracteres`, contados con
    `characters`) y, por si acaso, no más de 4096 bytes, que es lo que acepta la API. Con 500 caracteres casi siempre
    caben: 500 emojis comunes son 2,000 bytes. Solo un texto de puros emojis compuestos (una familia ocupa 18 bytes)
    podría pasarse, y entonces se avisa igual.

## Archivos

| Archivo | Qué |
|---|---|
| `ui/capsulas/view_models/capsulas_viewmodel.dart` | `CapsulasViewModel`: |
| | • lista ordenada, hábitos activos, hábito fijo y objetivo inicial; |
| | • mensaje y sus caracteres, objetivo y `puedeSellar`; |
| | • `agregarFoto` (explicación → permiso → foto), `quitarFoto`, `abrirAjustes`; |
| | • comandos `cargar`, `sellar` y `abrir`, y la cápsula leída; |
| | • al desecharse borra la foto sin sellar |
| `ui/capsulas/widgets/pantalla_capsulas.dart` | La pantalla: una columna en el teléfono y dos en escritorio; diálogos de permiso y avisos |
| `ui/capsulas/widgets/formulario_capsula.dart` | "Nueva cápsula" y la tarjeta azul del hábito |
| `ui/capsulas/widgets/lista_capsulas.dart` | "Mis cápsulas" y `FilaCapsula` |
| `ui/capsulas/widgets/tarjeta_capsula_leida.dart` | La cápsula abierta, con su foto |
| `data/services/fotos/servicio_fotos.dart` | `ServicioFotos`, `FuenteFoto`, `PermisoFoto` y `ServicioFotosEnMemoria` |
| `data/services/fotos/servicio_fotos_dispositivo.dart` | Cámara y galería en el teléfono, y la carpeta privada |
| `data/services/fotos/fotos_plataforma*.dart` | Qué servicio usa cada plataforma |
| `data/repositories/capsulas/capsulas_repository_local.dart` | La copia local y la foto |
| `data/repositories/capsulas/capsulas_repository*.dart` | `crear(…, rutaFoto)` y `foto(id)`; el mensaje de 422 del *fake* dice "7, 30 o 66" |
| `data/services/base_local/almacen_local.dart` | `guardarFotoCapsula`, `fotoCapsula` y `marcarCapsulaAbierta` (en la tabla `capsulas`, que ya existía) |
| `domain/models/capsula.dart` | `Capsula.abierta(…)` y `faltan` |
| `utils/validadores.dart` | El objetivo 7/30/66; el mensaje en caracteres (`caracteres`) |
| `config/constantes.dart` | `mensajeCapsulaMaxCaracteres = 500` |
| `android/app/src/main/AndroidManifest.xml` | `allowBackup="false"` y `fullBackupContent="false"` |
| `config/dependencias.dart` | `ServicioFotos` y la capa local de cápsulas |
| `routing/router.dart` | `/capsulas` y `/capsulas/nueva` abren `PantallaCapsulas` (antes, provisionales) |
| `l10n/app_es.arb` | Textos de la pantalla |

## Pruebas

| Tipo | Archivo | Cuántas | Qué cubren |
|---|---|---|---|
| Unitarias | `test/unit/capsulas/capsulas_viewmodel_test.dart` | 19 | Ver el desglose abajo |
| Unitarias | `test/unit/capsulas/fotos_y_copia_local_test.dart` | 5 | Ver el desglose abajo |
| Unitarias | `repositorios_api_test`, `repositorios_fake_test`, `validadores_test`, `dependencias_almacen_test` | ajustes | Ver el desglose abajo |
| Widget | `test/widget/capsulas/capsulas_test.dart` | 11 | Ver el desglose abajo |
| Widget | `habitos_test`, `recomendados_test` | ajustes | Al crear con cápsula: el nombre del hábito, nunca su id, y los 30 días elegidos |
| Golden | `test/golden/capsulas_golden_test.dart` | 3 | Teléfono, escritorio y web, para compararlos con el bosquejo 08 |
| Integración | `integration_test/capsulas_test.dart` | 1 | Ver el desglose abajo |
| Integración | `integration_test/habitos_test.dart` | ajuste | El nombre del hábito en lugar del id |

**Qué cubre cada una:**
- **`capsulas_viewmodel_test` (19):**
  - el orden de la lista;
  - hábito fijo y objetivo inicial; un 21 en la dirección se ignora; hábito que ya no existe; cuenta sin hábitos;
  - sin red: con copia se ven; sin copia, el error;
  - 500 caracteres (un emoji cuenta uno) y solo 7/30/66;
  - sellar sin foto, sellar con foto (la foto toma el id y su ruta queda en la base), y sin red se conservan el
    mensaje y la foto;
  - permisos: explicación antes, negado, negado para siempre y Ajustes;
  - cancelar, quitar y salir sin sellar borran la foto;
  - en escritorio no hay cámara;
  - abrir la lista: el mensaje, y queda abierta también en la copia;
  - 409 "Racha 2 de 7"; abrir con foto y abrirla otra vez; sin red no se abre y la tabla nunca guarda el mensaje.
- **`fotos_y_copia_local_test` (5):**
  - estados de `permission_handler` → `PermisoFoto`;
  - qué servicio usa cada plataforma;
  - la foto se encuentra por el id después de cerrar sesión;
  - sin red, sellar no guarda ni mueve nada;
  - la copia local nunca trae el mensaje.
- **Ajustes en las pruebas existentes:**
  - `repositorios_api_test`: el cuerpo de `POST /capsulas` es exactamente `habito_id`, `mensaje`, `racha_objetivo` y
    `tiene_foto`; la ruta de la foto nunca viaja;
  - `repositorios_fake_test` y `validadores_test`: 21 → 422 y 30 sí; 500 caracteres, emojis y el tope de 4096 bytes;
  - `dependencias_almacen_test`: 20 proveedores.
- **`capsulas_test` (11, widget):**
  - teléfono: la tarjeta del hábito, el contador, Cámara y Galería, 7/30/66 sin 21 y el orden de la lista;
  - escritorio: dos columnas y el aviso, sin cámara;
  - el contador cuenta caracteres, se recorta en 500 y el caso de más de 4096 bytes da error;
  - sellar avisa, limpia el formulario y la cápsula entra a la lista;
  - abrir muestra la tarjeta azul y la fila pasa a "Leer"; una sellada da 409;
  - permisos: Cancelar no pide; Continuar pide y agrega la foto; Quitar foto; negado y negado para siempre con
    **Abrir ajustes**;
  - nueva cápsula con el nombre (no el id) y sin selector;
  - la tarjeta de la cápsula abierta con su foto y la fecha en que se escribió;
  - cuenta sin hábitos.
- **`integration_test/capsulas_test.dart` (1):** entrar → crear "Meditar" con cápsula de 30 días → "Nueva cápsula ·
  Meditar" → mensaje → Cámara (explicación y permiso) → Sellar → aparece "0 de 30 días" → "Dormir 7 h" da "Racha 2 de
  7" → abrir "Tomar agua".

**Resultado:**
- **Pruebas:** 788 de 788 en verde (38 nuevas; 745 sin goldens), más las 10 de integración en Linux. La de
  cápsulas también pasa con ventanas chicas (1000 × 560 y 700 × 480) y en tamaño teléfono.
- **`flutter analyze`:** sin avisos.
- **Cobertura:** 97.4 % sin contar el código generado ni los datos de demo; ViewModels, 98.4 %; el módulo de
  cápsulas, de 95 a 100 %.
  `servicio_fotos_dispositivo.dart` llama a la cámara del sistema y no se ejecuta en las pruebas; su traducción de
  permisos sí está probada.
- **Compilación:** compilan web, Linux y el APK.

## Cómo probarlo

Con `flutter run -d linux --dart-define=KAIZEN_FUENTE=fake`, como Daniela (`KaizenDemo2026!`):

1. **Cápsulas** en el riel: el aviso de que la foto solo se agrega desde el teléfono; en "Mis cápsulas", "Tomar agua"
   lista con **Abrir**, "Dormir 7 h" 2 de 7 y "Ejercicio" 8 de 66.
2. **Abrir** "Tomar agua": la tarjeta azul con su mensaje; la fila pasa al final con **Leer**.
3. Toca "Dormir 7 h": "Racha 2 de 7".
4. Elige **Leer**, escribe un mensaje con un emoji (el contador suma 1), **7 días** → **Sellar cápsula**.
5. **Hábitos → Nuevo hábito → Hábito personalizado** con cápsula de 30 días → **Guardar hábito**: abre "Nueva cápsula"
   con el nombre del hábito debajo y 30 días elegido.
6. En el teléfono (APK en modo *fake*): **Cámara** → la explicación → **Continuar** → el permiso del sistema → la
   foto en miniatura. Niégalo dos veces para ver **Abrir ajustes**.
