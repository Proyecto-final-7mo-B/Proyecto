# Paso 13 · Laboratorio personal

**Estado:** terminado · **Fecha:** 28-nov-2026 · **Contrato:** v1.7 (§6.8, sin cambios) · **IA:** asistido (Claude), revisado por Samuel Rizo

La pantalla del bosquejo 07 (`/laboratorio`; "Lab" en la barra inferior del teléfono). Reúne lo que el usuario registra
de sí mismo y lo que el ETL del HomeLab encuentra en sus datos:

- **Señal de hoy:** ánimo y energía de 1 a 5 (un botón por número, el elegido en marino) y **Guardar señal**. Si ya
  la guardó, dice "Guardada hoy"; cambiar un valor vuelve a pedir guardar. Una señal por día: la nueva reemplaza a la
  anterior.
- **Consentimiento:** la señal es opcional. Sin consentimiento, la tarjeta explica para qué sirve y ofrece **Activar
  señal del día**, que abre un diálogo (para qué se usa, que es opcional y que retirarlo borra las señales). Si la API
  responde 403 `consentimiento-requerido` al guardar (por ejemplo, se retiró en otro dispositivo), se abre el mismo
  diálogo; al aceptar se guarda la señal que ya estaba elegida.
- **Tendencia de 30 días:** ánimo (línea continua) y energía (punteada, para no depender solo del color), con los
  promedios y los días con señal. Con menos de 2 señales, una invitación a registrar.
- **Esta semana notamos:** las perspectivas de la última semana completa, con ‹ › para ir hasta 12 semanas atrás.
  Cada tarjeta lleva ícono, título, el texto de la API, el número grande y los hábitos relacionados (cada uno abre su
  detalle):

  | Tipo | Título | Número | Nota |
  |---|---|---|---|
  | `asociacion` | "Ejercicio y energía" | +0.8 | "17 días de datos" |
  | `franja_horaria` | "Tu mejor franja" | Noche | la categoría |
  | `riesgo_abandono` | "Riesgo de abandono" | 40 % | "Constancia de los últimos 7 días" y **Ver escalera** |
  | `capsula_cercana` | "Cápsula cercana" | 5 d | "Racha objetivo: 7 días" y **Cápsulas** |
  | `rango_evidencia` (v1.6) | "Aeróbico moderado según la evidencia" | 210 | la frase de la evidencia, "Recomendado: 150–300 · Dentro de lo recomendado" |
  | `habito_formado` (v1.6) | "Hábito formado" | 66 d | "66 días es la mediana científica: a cada quien le toma distinto" |
  | otro (nuevo) | la categoría o "Perspectiva" | — | solo el texto |

- **Estados de las perspectivas:**
  - menos de 14 días de datos: "Aún no hay suficientes datos";
  - semana sin patrones: "Esta semana no encontramos patrones nuevos";
  - analítica caída (503 `analitica-no-disponible`): **lo último guardado** en el dispositivo, con el aviso "Te
    mostramos lo último guardado". Si la semana nueva aún no tiene copia, se muestra la más reciente que haya. Sin
    ninguna copia, el error con Reintentar. La señal sigue funcionando.
- **Leyenda fija** al final: "Muestra asociaciones, no causas. No sustituye orientación médica." Aparece en todos los
  estados.
- En el teléfono va todo en una columna (señal, perspectivas, tendencia); en escritorio y web, la señal y la
  tendencia a la izquierda y las perspectivas de dos en dos, con la misma altura por renglón.

**Cambio respecto al bosquejo:** "Energía según hábito" y el "Mapa de hábitos y energía" se reemplazaron por la
tendencia de 30 días. El contrato no da la energía por hábito, y la app no calcula asociaciones por su cuenta: eso lo
hace el ETL y llega en las perspectivas.

## Respaldo científico

Documento 09 de la investigación científica del proyecto ("Laboratorio personal: señal del día y perspectivas"):

- medir en el momento y no de memoria (F54, evaluación ecológica momentánea);
- ánimo y energía por separado: valencia y activación (F55);
- ejercicio–energía y sueño–ánimo son asociaciones con respaldo (F56, F57);
- "asociaciones, no causas": quien analiza sus propios datos tiende a atribuir causas sin rigor (F58);
- el mínimo de 14 días es una regla de diseño del ETL, no un umbral científico (confianza baja, así se declara).

Sin fuentes en la pantalla (regla del 27-nov): están en el detalle del hábito y en Acerca de Kaizen.

## Datos

- `GET /cuenta` (contrato §6.2): `consentimiento_senales`. Si no responde (sin red), la pantalla deja intentar y la API
  decide (403).
- `GET /senales?desde=&hasta=` (30 días que terminan hoy) y `POST /senales` (§6.8).
- `GET /laboratorio/perspectivas?semana=2026-W47` (§6.8). La semana ISO se calcula en la app (`Fechas.semanaIso` y
  la nueva `Fechas.lunesDeSemanaIso`).
- `PUT /cuenta/consentimientos {"senales": true}` (§6.2) al activar la señal.
- **Modelo:** `Perspectiva` lee los campos de `rango_evidencia` (`subcategoria`, `zona`, `volumen`, `optimo_desde`,
  `optimo_hasta`, `cita`) y de `habito_formado` (`dias`). Una zona desconocida se lee como `sin_referencia`.
  `laboratorio.g.dart` regenerado; los demás `.g.dart` no cambian.
- **Copias locales** (capa del Paso 8):
  - `SenalesRepositoryLocal`: las señales se guardan en la tabla `senales` (ya existía); sin red se leen de ahí.
    Guardar **exige servidor** (como crear un hábito): la señal es opcional y el contrato solo reintenta lecturas y
    check-ins (§8, regla 3). Si llega, también se guarda en la copia.
  - `LaboratorioRepositoryLocal`: cada semana se guarda como JSON en `marcas` (`perspectivas:2026-W47`) y se recuerda
    la más reciente. Sin red se usa la copia de esa semana; con 503, la pantalla la pide con `guardadas()` (método
    nuevo de `LaboratorioRepository`; la API y el *fake* solos devuelven `null`).
  - Al cerrar sesión se borran con el resto de la base local.
- **Fake:** las perspectivas salen de los hábitos de cada usuario (Daniela ve las 7; Lucía, solo las de Leer y Tomar
  agua) con las categorías del catálogo v1.6 (antes decía "Lectura" y "Aprendizaje"). "Datos suficientes" se decide
  con las señales guardadas hasta el domingo de la semana pedida; una semana mal escrita responde 422.

## Archivos

| Archivo | Qué |
|---|---|
| `ui/laboratorio/view_models/laboratorio_viewmodel.dart` | `LaboratorioViewModel`: consentimiento, señales recientes, `elegirAnimo`/`elegirEnergia`, `puedeGuardar`, `guardadaHoy`, `pideConsentimiento`, promedios; perspectivas por semana (`semanaAnterior`/`semanaSiguiente`, `desdeCopia`, `errorPerspectivas`); comandos `cargar`, `guardarSenal` y `activarSenales` |
| `ui/laboratorio/widgets/pantalla_laboratorio.dart` | La pantalla: una columna en el teléfono, dos en escritorio; diálogo de consentimiento; sección de perspectivas con sus estados; leyenda |
| `ui/laboratorio/widgets/tarjeta_senal_dia.dart` | Señal de hoy (botones 1–5 con su etiqueta para lectores de pantalla) o la invitación a activarla |
| `ui/laboratorio/widgets/tarjeta_perspectiva.dart` | Una perspectiva; `TarjetaPerspectiva.vista` decide ícono, color, título, número y nota por tipo |
| `ui/laboratorio/widgets/grafica_senales.dart` | Tendencia de 30 días (`fl_chart`), con su descripción para lectores de pantalla |
| `data/repositories/senales/senales_repository_local.dart` | Copia local de las señales |
| `data/repositories/laboratorio/laboratorio_repository_local.dart` | Copia local de las perspectivas por semana |
| `data/repositories/laboratorio/laboratorio_repository*.dart` | `guardadas()` en la interfaz, la API y el *fake*; *fake* por usuario y por semana |
| `data/services/base_local/almacen_local.dart` | `guardarSenales`, `senales`, `haySenalesGuardadas` |
| `domain/models/laboratorio.dart` (+ `.g.dart`) | Tipos `rango_evidencia` y `habito_formado` y sus campos |
| `utils/fechas.dart` | `lunesDeSemanaIso` |
| `config/dependencias.dart` | Las copias locales del Laboratorio en la capa local |
| `routing/router.dart` | `/laboratorio` abre `PantallaLaboratorio` (antes, provisional) |
| `l10n/app_es.arb` | Textos de la pantalla |

## Pruebas

| Tipo | Archivo | Cuántas | Qué cubren |
|---|---|---|---|
| Unitarias | `test/unit/laboratorio/laboratorio_viewmodel_test.dart` | 10 | Abrir (consentimiento, 29 señales en 30 días, nada elegido); elegir solo 1–5, guardar, "guardada hoy", reemplazar la del día, reabrir con la de hoy elegida; sin consentimiento: lo pide y activarlo guarda la elegida; 403 con la cuenta sin responder; sin red sin copia (error) y con copia (se ven, no se guarda); semana W47 con los 6 tipos y la fecha del cálculo; W45 (14 días) sí, W44 (7) no, tope de 12 semanas; 503 sin copia, Reintentar, con copia y otra semana sin copia; 503 en una semana nueva → la más reciente; Lucía |
| Unitarias | `test/unit/laboratorio/repositorios_locales_test.dart` | 4 | La capa local envuelve al Laboratorio; señales sin red (rango pedido), guardar sin red no guarda, una por día; copias por semana, la más reciente no retrocede, ida y vuelta de los campos v1.6; cerrar sesión borra las copias |
| Unitarias | `test/unit/laboratorio/vista_perspectiva_test.dart` | 4 | Signo del delta, franjas (incluida una desconocida), color y nota por zona, tipos sin datos y tipo nuevo |
| Unitarias | `modelos_test`, `fechas_test`, `repositorios_fake_test`, `repositorios_api_test` | 1 + 1 + 1 + ajuste | JSON de `rango_evidencia` y `habito_formado` (zona desconocida); `lunesDeSemanaIso` con cambios de año y 14 meses de ida y vuelta; *fake* por semana y por usuario, semana inválida; `guardadas()` de la API |
| Widget | `test/widget/laboratorio/laboratorio_test.dart` | 8 | Teléfono: ☰, señal, las 7 tarjetas con su número y nota, tendencia, leyenda, sin fuentes; guardar ("Guardada hoy", etiqueta "Ánimo 4 de 5"); sin consentimiento (Cancelar y Activar); 403 abre el diálogo; 503 sin copia (Reintentar) y con copia; semanas ‹ › y datos insuficientes; escritorio en dos columnas, Ver escalera y el detalle del hábito |
| Widget | `pantalla_hoy_test`, `busqueda_test` | ajustes | "¿Cómo te sientes hoy?" y Ctrl K → "lab" abren el Laboratorio |
| Golden | `test/golden/laboratorio_golden_test.dart` | 3 | Teléfono, escritorio y web, para compararlos con el bosquejo 07 |
| Integración | `integration_test/laboratorio_test.dart` | 1 | Entrar → Laboratorio → ánimo 4 y energía 3 → Guardar → W44 sin datos suficientes → analítica caída: lo último guardado |

**Resultado:**
- **Pruebas:** 750 de 750 en verde (710 sin goldens), más las 9 de integración en Linux.
- **`flutter analyze`:** sin avisos.
- **Cobertura:** 97.8 %; ViewModels, 98.5 %.
- **Compilación:** compilan web, Linux y el APK.

## Cómo probarlo

Con `flutter run -d linux --dart-define=KAIZEN_FUENTE=fake`, como Daniela (`KaizenDemo2026!`):

1. **Laboratorio** en el riel (o **Lab** en el teléfono): "Señal de hoy" sin nada elegido, las 7 perspectivas de la
   semana pasada y la tendencia de 30 días.
2. Elige **ánimo 4** y **energía 3** → **Guardar señal**: "Guardada hoy". Cambia la energía: vuelve a aparecer el botón.
3. Toca **‹** tres veces: tres semanas antes de la última completa aún no había 14 días de datos.
4. En "Riesgo de abandono", **Ver escalera** abre la Escalera de Estudiar inglés; en "Hábito formado", **Tomar agua**
   abre su detalle.
5. Entra como `nuevo@kaizen.test`: la señal está apagada → **Activar señal del día** → **Activar**, y ya se puede
   guardar. Sus perspectivas dicen "Aún no hay suficientes datos".
6. En Hoy, **¿Cómo te sientes hoy?** también abre el Laboratorio.
