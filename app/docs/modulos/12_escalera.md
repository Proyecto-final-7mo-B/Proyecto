# Paso 12 · Escalera Kaizen y menú lateral del teléfono

**Estado:** terminado · **Fecha:** 27-nov-2026 · **Contrato:** v1.7 (§6.4 y §6.6, sin cambios) · **IA:** asistido (Claude), revisado por Samuel Rizo

La pantalla del bosquejo 06, con la Escalera v2 del respaldo científico. Las reglas viven en la base
(`sp_generar_sugerencias`); la pantalla las hace visibles:

- **La escalera dibujada:** una barra por nivel, con la altura proporcional a la meta.
  - Los alcanzados (los últimos 5) van en azul claro; el actual, en marino con **"Aquí vas"**.
  - Hasta **2 niveles proyectados**, con borde punteado ("aún no son metas"): +10 % al paso de la unidad, sin pasar del óptimo. Es el mismo cálculo que "nivel 3 de 5" del detalle del hábito. Si hay una subida pendiente, el primero es su meta propuesta.
- **Banda de lo recomendado** detrás de las barras (el óptimo de la evidencia, por sesión), con una frase según la zona: "la Escalera te acerca poco a poco", "Estás dentro de lo recomendado" o "tu meta está arriba".
- **Micro-paso sugerido** con su **motivo** en palabras ("Cumpliste 93 % en 14 días: estás listo para un paso más"; "Tu meta pasa de lo que recomienda la evidencia: más no siempre es mejor") y **Aceptar / Mantener**.
- **Si no hay micro-paso**, lo que dice la Escalera:
  - **Ritmo ideal según la evidencia** (en el óptimo ya no sube);
  - arriba de lo recomendado;
  - meta excesiva;
  - un límite que se reduce;
  - sin rango científico;
  - **apagada**, con "Editar hábito".
- **Cómo se decide:** las reglas v2 en palabras simples y "Tú siempre decides". "¿En qué nos basamos?" abre Acerca de Kaizen.
- **Historial de ajustes:** del más reciente al más viejo ("16 oct · 8.5 → 10 min · por tu constancia · Aceptado") y "Hábito creado en nivel 1".
- **Dos entradas:**
  - `/escalera`: la sección del riel y de la barra superior; se elige el hábito con chips, primero el que tiene micro-paso;
  - `/habitos/:id/escalera`: "Ver escalera" del detalle del hábito, con regresar al detalle.
  - En el teléfono, además, desde el menú lateral.

**Menú lateral del teléfono** (revisión de Jael, 27-nov):
- Un botón **☰** a la izquierda del encabezado de cada pantalla principal (Hoy, Hábitos, Progreso, Lab y Perfil) abre un menú que reúne lo que no cabe en la barra inferior y antes estaba repartido entre Hoy, Perfil y el detalle del hábito:
  - **Secciones:** Escalera Kaizen, Cápsulas, Logros, Mi semana y Acerca de Kaizen;
  - **Tu cuenta:** Perfil, Notificaciones y Privacidad;
  - **Cerrar sesión**, al final.
- Marca la opción en la que está el usuario y se cierra al elegir. Cada opción se abre encima: "regresar" vuelve a donde estaba.
- Solo existe en el teléfono: escritorio y web tienen el riel o la barra superior.
- Los accesos de contexto se quedan ("Último logro" en Hoy, "Ver escalera" en el hábito, los botones de Perfil).

**Sin citas en esta pantalla** (regla del 27-nov): el plan del 26-nov pedía "motivo con su cita". Queda el motivo en
palabras; las fuentes están en el detalle del hábito y en Acerca de Kaizen.

## Respaldo científico

`Evidencias_generales/12_investigacion_cientifica/02_micro_pasos_y_escalera.md`, sección **"La pantalla Escalera
Kaizen (Paso 12, 27-nov)"**:

- la banda y que más no siempre es mejor (F11, F12 y el doc. 03);
- la proyección cercana (gradiente de meta, F07 y F10);
- sin proyección en el óptimo y bajar lo excesivo (F12, F22, F33);
- el motivo sin culpa (F09);
- la autonomía (F06);
- primero lo que necesita decisión (doc. 07).

## Datos

- `GET /habitos/{id}/escalera` (contrato §6.4): niveles, sugerencia pendiente e historial. El modelo `CambioEscalera`
  ahora lee el **`motivo`** de cada cambio, que el contrato ya traía (`escalera.g.dart` regenerado; los demás `.g.dart`
  no cambian).
- La evaluación (zona, óptimo, paso) viene del hábito (`GET /habitos?fecha=` o `GET /habitos/{id}`).
- Responder: `POST /escalera/sugerencias/{id}/respuesta`. Si otro dispositivo ya la respondió (409
  `sugerencia-resuelta`), la pantalla se recarga y ya no la muestra.
- **Correcciones del *fake*:**
  - al responder una sugerencia se perdían su `motivo` y su `cita`;
  - el historial de los hábitos de la demo incluye los cambios de nivel sembrados como subidas aceptadas (en la base vienen de `sugerencia_ajuste`).

## Archivos

| Archivo | Qué |
|---|---|
| `ui/escalera/view_models/escalera_viewmodel.dart` | `EscaleraViewModel`: hábitos (primero con micro-paso), `situacion`, `proyectados`, `escalones`, `banda`, `pendiente`, `historial`, `elegir`, `responder` |
| `ui/escalera/widgets/dibujo_escalera.dart` | La escalera: barras, "Aquí vas", proyecciones punteadas y la banda de lo recomendado (con su descripción para lectores de pantalla) |
| `ui/escalera/widgets/pantalla_escalera.dart` | La pantalla: selector, dibujo, micro-paso o situación, "Cómo se decide" e historial; una columna en el teléfono y dos en escritorio |
| `domain/models/escalera.dart` (+ `.g.dart`) | `CambioEscalera.motivo` |
| `data/repositories/habitos/habitos_repository_fake.dart`, `escalera/escalera_repository_fake.dart` | Historial con los niveles sembrados; responder conserva `motivo` y `cita` |
| `routing/router.dart` | `/escalera` y `/habitos/:id/escalera` abren `PantallaEscalera` (antes, provisionales) |
| `ui/core/adaptativo/menu_movil.dart` | Menú lateral: `MenuMovil` (para abrirlo), `BotonMenu` (☰, solo en el shell del teléfono), `gruposDelMenu` y `MenuLateral` |
| `ui/core/adaptativo/shell_movil.dart` | El shell del teléfono lleva el menú (`drawer`) |
| `ui/core/widgets/encabezado_pantalla.dart`, `ui/hoy/widgets/pantalla_hoy.dart` | El botón ☰ a la izquierda del encabezado (en Hoy, del saludo) |
| `ui/core/adaptativo/destinos.dart` | Comentario: qué hay en la barra inferior y qué en el menú |
| `l10n/app_es.arb` | Textos de la pantalla |

## Pruebas

| Tipo | Archivo | Cuántas | Qué cubren |
|---|---|---|---|
| Unitarias | `test/unit/escalera/escalera_viewmodel_test.dart` | 9 | Leer: el orden, 3 alcanzados + "Aquí vas" + 2 proyectados (el primero, la subida pendiente), "nivel 3 de 5", banda 30–60, motivo, historial; elegir otro (ritmo ideal, apagada; el mismo no recarga); excesiva propone bajar; sin referencia +10 % sin banda; aceptar recarga; 409 recarga; sin hábitos; error; la de un hábito; uno que no existe; más de 5 niveles |
| Unitarias | `repositorios_fake_test` | ajuste | El historial con los niveles sembrados y el motivo de la subida aceptada |
| Widget | `test/widget/escalera/escalera_test.dart` | 8 | Teléfono: título, "nivel 3 de 5", 5 escalones, banda y su explicación, motivo, "Cómo se decide", historial, sin fuentes. Aceptar (nivel 4 de 6); Mantener ("Mantenido"); escritorio: riel, chips, ritmo ideal, apagada → Editar; excesiva → "Ajustaste tu meta a 240 min"; "¿En qué nos basamos?"; sin hábitos; error y Reintentar; regresar al detalle |
| Widget | `habitos_test`, `navegacion_test` | ajustes | "Ver escalera" abre la Escalera con el mismo "nivel 3 de 5"; la ruta del plan |
| Widget | `test/widget/menu/menu_movil_test.dart` | 5 | ☰ en Hoy abre el menú con todas las opciones (sin Admin en el teléfono) y se cierra; cada opción abre su pantalla y regresar vuelve a Hoy; también en otras pantallas y marca dónde está; Cerrar sesión; escritorio y web sin ☰ |
| Golden | `test/golden/escalera_golden_test.dart` | 3 | Teléfono (la de Leer), escritorio y web, para compararlas con el bosquejo 06 |
| Golden | `navegacion_golden_test` (`menu_movil`) y regeneradas | 1 + 3 | El menú abierto; `shell_movil`, `hoy_movil` y `habitos_lista_movil` llevan el ☰ |
| Integración | `integration_test/escalera_test.dart` | 1 | Entrar → Escalera → Leer nivel 3 de 5 → Aceptar → nivel 4 y el historial → Ejercicio: ritmo ideal |

**Resultado:**
- **Pruebas:** 718 de 718 en verde (681 sin goldens), más las 8 de integración en Linux.
- **`flutter analyze`:** sin avisos.
- **Cobertura:** 97.7 %; ViewModels, 98.7 %.
- **Compilación:** compilan web, Linux y el APK.

## Cómo probarlo

Con `flutter run -d linux --dart-define=KAIZEN_FUENTE=fake`, como Daniela (`KaizenDemo2026!`):

1. **Escalera** en el riel: Leer va primero (tiene micro-paso). "Leer · nivel 3 de 5", "Aquí vas" en 10 min, dos niveles punteados y la banda verde de 30–60 min.
2. **Aceptar:** "Subiste al nivel 4: tu nueva meta es 11 min" y el cambio aparece en el historial.
3. Elige **Ejercicio**: "Ritmo ideal según la evidencia". Elige **Estudiar inglés**: la Escalera está apagada, con "Editar hábito".
4. Entra como el admin (`admin@kaizen.test`): "Repasar apuntes" pasa del máximo y la Escalera propone 300 → 240 min.
5. En el teléfono: toca **☰** en Hoy → **Escalera Kaizen**, o abre un hábito → **Ver escalera**. En el mismo menú están Logros, Cápsulas, Mi semana, Acerca de Kaizen, Notificaciones, Privacidad y Cerrar sesión.
