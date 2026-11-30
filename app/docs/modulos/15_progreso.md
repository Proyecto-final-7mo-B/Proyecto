# Paso 15 · Progreso y Mi semana

**Estado:** terminado · **Fecha:** 29-nov-2026 · **Contrato:** v1.9 (§6.7, con la aclaración de los nulos del 29-nov) · **IA:** asistido (Claude), revisado por Samuel Rizo

Las pantallas del bosquejo 05 (`/progreso`; **Progreso** en la barra del teléfono y en el riel) y del bosquejo móvil 09
(`/progreso/semana`, **Mi semana**). Antes eran provisionales. Va encima del Paso 13a.

## Progreso

- **Periodo:** Semana (lunes a domingo), Mes o Año, siempre hasta hoy. Cada periodo se pide una vez y se recuerda
  mientras la pantalla está abierta.
- **Indicadores:**
  - **Cumplimiento** del periodo con su **variación** contra el periodo anterior ("+6 %" en verde, "−11.3 %" en
    rojo; si no hay con qué comparar, no se muestra);
  - **Hábitos activos**;
  - en escritorio y web también **Mejor racha** (la de la categoría más larga) y **Crecimiento de metas**.
- **Cumplimiento diario:** una línea de 0 a 100 % con un punto por día del periodo. Las etiquetas son L…D en la semana,
  los días 1, 8, 15… en el mes y los meses en el año. Los días que todavía no llegan (o sin nada programado) vienen
  sin dato y la línea se corta. Solo el último día con dato lleva su punto, como en el bosquejo.
- **Mejores rachas** (teléfono, barras con su número) o **Rachas por categoría** (escritorio, columnas, la más larga en
  marino).
- **"Tus metas crecieron 18 %"** (o "bajaron", si la Escalera bajó metas excesivas): la meta vigente contra la del
  nivel 1, en promedio.
- **Meta semanal OMS** (solo en Semana): el mismo widget de Hoy.
- **Por hábito:** el % del periodo de cada hábito activo y, debajo del nombre, en qué zona de la evidencia está su meta
  ("Dentro de lo recomendado", "Por debajo…"). Van por prioridad y después por nombre.
- En el teléfono, **Mi semana** en el encabezado. En escritorio y web está en el riel.

## Mi semana

- **"23 de noviembre al 29 de noviembre"** bajo el título, con ‹ para regresar a Progreso.
- **Tarjeta azul:**
  - anillo con el % de la semana;
  - la **calificación**: "Semana sólida" (≥ 85 %), "Vas a buen ritmo" (de 50 % a 85 %), "Semana para retomar"
    (menos de 50 %) o "Semana sin hábitos programados";
  - "−11 % vs la anterior" y "Mejor racha: Leer, 34" (el hábito con la racha actual más larga).
- **Cumplimiento diario** de la semana, **Meta semanal OMS** y **Tus hábitos esta semana** (con su zona).

## Ajustes de la revisión de Jael (29-nov)

- **El año en barras por mes:** con 365 puntos la línea se leía mal. Ahora es "Cumplimiento por mes": una barra por
  mes con cumplidos ÷ programados de los días que ya pasaron; los meses sin datos quedan vacíos. La semana y el mes
  siguen en línea.
- **Laboratorio: ánimo y energía en barras por semana.** Antes eran dos líneas de 30 puntos. Ahora son dos barras por
  semana (lunes a domingo) con el promedio de cada una; las semanas sin señal quedan vacías.
- **"Meta semanal OMS · Ejercicio"**, con una línea que dice qué suma: los minutos de ejercicio aeróbico de la semana
  (moderado y vigoroso; un minuto vigoroso cuenta doble). Antes no se entendía qué evaluaba. Está en Hoy, Progreso y
  Mi semana.
- **La racha ya no "salta a 1 y regresa a 0":**
  - **qué pasaba:** al marcar, Hoy sumaba 1 a la racha antes de que respondiera el servidor, y el servidor la dejaba
    en 0 en dos casos: los hábitos "N por semana" (su racha es de **semanas completas**) y los días no programados
    (por ejemplo, un domingo en un hábito de lunes a viernes);
  - **ahora:** la estimación solo cambia en un día programado de un hábito diario o por días. Lo mismo en la
    estimación sin conexión (`AlmacenLocal.conCheckinLocal`).
- **El *fake* calculaba mal "Por hábito" en el año:** contaba los días anteriores a la creación del hábito. Ya no.

## Web: direcciones sin `#` (29-nov)

- **Qué cambió:** al publicar la app web en nodo1 se activó `usePathUrlStrategy()` en `lib/main.dart`. Para eso, el
  paquete `flutter_web_plugins` (viene con el SDK) se declara en `pubspec.yaml`. Fuera de web no hace nada.
- **Antes:** las direcciones eran `/#/hoy`.
- **Ahora:** son `/hoy`, `/progreso`, `/restablecer?token=…`.
- **Por qué:** el enlace del correo de recuperación (`…/restablecer?token=…`, PR #67 de Angel) abre directo su
  pantalla. Nginx responde `index.html` en cualquier ruta, así que recargar también funciona.
- **Detalle del despliegue:** `infraestructura/19_web_nodo1/README.md`.

## Fuentes del Laboratorio en "Acerca de" (29-nov)

- **Qué cambió:** la base agregó F54–F58 (documento 09 de la investigación) a `fuente_cientifica`, con el tema nuevo
  `laboratorio` (`db/cambios/2026-11-29_fuentes_laboratorio.sql`).
- **En la app:** "Acerca de Kaizen" agrupa por tema y ahora incluye "Laboratorio: señales y perspectivas"
  (`AcercaViewModel.temas`). El *fake* trae las 58 fuentes, como `GET /fuentes`.

## Cambios respecto a los bosquejos

- **"Antes y después de subir nivel" y "Hábitos y energía"** (Mi semana) se reemplazaron por la meta semanal OMS y los
  hábitos de la semana con su zona. El contrato no da el cumplimiento por nivel ni la energía por hábito y franja. La
  app no calcula asociaciones por su cuenta: eso lo hace el ETL y se ve en el Laboratorio (misma decisión que en el
  Paso 13).
- **"Tus metas crecieron 18 % en este trimestre"** dice "desde el nivel 1 de cada hábito", que es lo que mide
  `crecimiento_metas` (contrato §6.7).
- **"Descargar reporte"** (escritorio) no se incluyó: el reporte de datos está en la cuenta (ARCO, Paso 16) y los
  reportes con gráficas los genera el ETL (#33).

## Respaldo científico

- **Meta semanal OMS:** 150–300 min de actividad moderada a la semana; 1 min vigoroso = 2 moderados (F11, documento
  03).
- **Zonas por hábito:** las de la evidencia de cada subcategoría (documento 03), las mismas del formulario y del
  detalle.
- **La calificación de la semana usa los mismos umbrales de la Escalera** (documento 02): 85 % es "cumplimiento
  alto" y menos de 50 % es "para retomar". Son reglas de diseño, no umbrales científicos.

## Datos

- `GET /progreso?periodo=semana|mes|anio&fecha=<hoy>` (§6.7) y `GET /habitos` (zona y mejor racha; si falla, la
  pantalla funciona sin ellas).
- **Nulos (aclaración del 29-nov):** la API real manda todos los días del periodo.
  - **Pueden venir en `null`:**
    - `cumplimiento` de los días que no llegan o sin nada programado;
    - `cumplimiento` de un hábito o del periodo sin días programados;
    - `variacion` y `crecimiento_metas` sin con qué comparar.
  - El modelo (`ProgresoDia`, `ProgresoHabito` y `Progreso`) los acepta; `progreso.g.dart` se regeneró.
  - **Hoy** colorea el calendario y "Esta semana, por hábito" sin tronar con los nulos.
  - El ***fake*** hace lo mismo que la API (antes mandaba solo hasta hoy y nunca `null`).
- **Copia local** (`ProgresoRepositoryLocal`): la última respuesta de cada periodo se guarda como JSON en `marcas`. Sin
  red se ve esa copia, en Progreso y también en Hoy, con el aviso "Sin conexión" de siempre.

## Archivos

| Archivo | Qué |
|---|---|
| `ui/progreso/view_models/progreso_viewmodel.dart` | Ver el desglose abajo |
| `ui/progreso/widgets/pantalla_progreso.dart` | Progreso: una columna en el teléfono; 4 indicadores y columnas en escritorio |
| `ui/progreso/widgets/pantalla_mi_semana.dart` | Mi semana |
| `ui/progreso/widgets/grafica_cumplimiento.dart` | La línea diaria (`fl_chart`), con su descripción para lectores de pantalla |
| `ui/progreso/widgets/rachas_categoria.dart` | Barras o columnas por categoría |
| `ui/progreso/widgets/tarjetas_progreso.dart` | Crecimiento de metas y "Por hábito" |
| `data/repositories/progreso/progreso_repository_local.dart` | Copia local por periodo |
| `data/repositories/progreso/progreso_repository_fake.dart` | Todos los días del periodo y los nulos, como la API |
| `domain/models/progreso.dart` (+ `.g.dart`) | Campos que pueden ser `null` |
| `ui/hoy/view_models/hoy_viewmodel.dart` | El calendario de Hoy acepta días sin dato |
| `config/dependencias.dart`, `routing/router.dart`, `l10n/app_es.arb` | Copia local, rutas (antes provisionales) y textos |
| `ui/laboratorio/widgets/grafica_senales.dart` | Ánimo y energía en barras por semana (`porSemana`) |
| `ui/hoy/widgets/panel_hoy.dart` | "Meta semanal OMS · Ejercicio" y qué suma |
| `ui/hoy/view_models/hoy_viewmodel.dart`, `data/services/base_local/almacen_local.dart` | La racha estimada solo cambia si el día cuenta |
| `main.dart`, `pubspec.yaml`, `pubspec.lock` | Web: `usePathUrlStrategy()` y `flutter_web_plugins` |

**`progreso_viewmodel.dart`:**
- el periodo y los datos de cada periodo;
- el cumplimiento diario, la mejor racha y el hábito con la mejor racha;
- "por hábito" con su zona;
- la calificación de la semana;
- los errores al abrir y al cambiar de periodo, con reintentar.

## Pruebas

| Tipo | Archivo | Cuántas | Qué cubren |
|---|---|---|---|
| Unitarias | `test/unit/progreso/progreso_viewmodel_test.dart` | 6 | Ver el desglose abajo |
| Unitarias | `repositorios_fake_test`, `repositorios_api_test` | ajuste y 1 nueva | Ver el desglose abajo |
| Widget | `test/widget/progreso/progreso_test.dart` | 6 | Ver el desglose abajo |
| Widget | `navegacion_test` (y la integración) | ajuste | "Progreso" abre la pantalla real |
| Golden | `test/golden/progreso_golden_test.dart` | 5 | Progreso en teléfono, escritorio, web y el año en barras, y Mi semana en el teléfono |
| Golden | `hoy_*`, `shell_*`, `laboratorio_*` | regeneradas | La tarjeta de la meta OMS y la gráfica del Laboratorio |
| Unitarias | `test/unit/laboratorio/grafica_senales_test.dart`, `hoy_viewmodel_test` | 1 y 1 | Ver el desglose abajo |
| Integración | `integration_test/progreso_test.dart` | 1 | Ver el desglose abajo |

**Qué cubre cada una:**
- **`progreso_viewmodel_test` (6):**
  - la semana de hoy, con los días futuros sin dato;
  - cambiar a mes y año pide cada periodo una sola vez y con la fecha de hoy;
  - "por hábito" con su zona y su orden;
  - la calificación y la cuenta sin hábitos (todo `null`, sin tronar);
  - error al abrir y al cambiar de periodo, con reintentar;
  - sin red, la copia de ese periodo (el año sin copia da el error).
- **`repositorios_fake_test` y `repositorios_api_test`:**
  - el *fake* manda 7 días, con los futuros en `null`, y 30 días en el mes;
  - la API acepta los nulos de la respuesta real.
- **`progreso_test` (6, widget):**
  - teléfono: los 2 indicadores, la gráfica, las rachas, "Por hábito", la meta OMS y el botón **Mi semana**;
  - mes (30 días) y año (365) sin la meta OMS;
  - escritorio: 4 indicadores, y la gráfica y las rachas lado a lado;
  - cuenta sin hábitos: "—", "Aún no hay días…" y sin tarjeta de crecimiento;
  - Mi semana: el rango de fechas, la calificación, "Mejor racha: Leer, 34" y los hábitos;
  - las etiquetas del eje.
- **Ajustes del 29-nov:**
  - `grafica_senales_test`: las semanas que tocan los 30 días, el promedio de cada una y la semana sin señal;
  - `hoy_viewmodel_test`: en "N por semana" y en un día no programado la racha no se estima, en un diario sí;
  - `progreso_test`: el año en barras por mes (cumplidos ÷ programados, no el promedio de los días);
  - `progreso_viewmodel_test`: en el año, "Por hábito" solo cuenta desde que existe el hábito;
  - `panel_hoy_test`: la meta OMS se lee con lo que suma.
- **`integration_test/progreso_test.dart` (1):** entrar → Progreso (7 días; jueves a domingo sin dato) → Mes (30) →
  Año (365) → Mi semana. Pasa también con ventanas de 1000 × 560 y 700 × 480.

**Resultado:**
- **Pruebas:** 818 de 818 en verde (770 sin goldens), más las 12 de integración en Linux.
- **`flutter analyze`:** sin avisos.
- **Cobertura:** 97.3 % sin el código generado ni los datos de demo; ViewModels, 98.6 %; el módulo de progreso, de
  96 a 100 %.

## Cómo probarlo

Con `flutter run -d linux --dart-define=KAIZEN_FUENTE=fake`, como Daniela (`KaizenDemo2026!`):

1. **Progreso:** la semana con su %, la variación, la línea (los días que faltan quedan vacíos), las rachas por
   categoría y cada hábito con su zona.
2. **Mes** y **Año**: el mes en línea y el año en barras por mes; la meta OMS solo está en Semana.
3. **Laboratorio:** ánimo y energía en barras por semana. En **Hoy**, marca un hábito "N por semana": la racha no
   salta a 1.
4. **Mi semana** (riel, o el botón del encabezado en el teléfono): la calificación, contra la semana anterior y la
   mejor racha.
5. Entra como `nuevo@kaizen.test`: sin hábitos, los indicadores dicen "—" y nada truena.
