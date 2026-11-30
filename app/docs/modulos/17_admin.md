# Paso 17 · Panel de administración e indicadores

**Estado:** terminado · **Fecha:** 30-nov-2026 · **Contrato:** v1.10 (§6.10) · **IA:** asistido (Claude), revisado por Samuel Rizo

Las pantallas de los bosquejos 09 (`/admin`, **Panel de administración**) y 10 (`/admin/indicadores`, **Dashboard de
indicadores**). Solo en escritorio y web, y solo con rol admin: la guarda del router lo revisa y la API lo vuelve a
verificar (403 `rol-insuficiente`; en la base, KZ010). Antes eran provisionales; con este paso **ya no queda ninguna
pantalla provisional**. Va encima del Paso 16.

## Panel (bosquejo 09)

- **Indicadores clave:** usuarios activos con su variación, cumplimiento global, **nodos en línea** ("3 de 3") y
  categorías activas.
- **Usuarios** con el correo **enmascarado** (`v_usuario_admin`; el nombre completo nunca llega al panel):
  - filtros por región y por estado (Todos, Activos, Suspendidos);
  - búsqueda por **correo exacto** (la API busca por HMAC: no hay búsqueda parcial, a propósito);
  - 8 por página, con "1–8 de 50" y anterior/siguiente;
  - **Suspender** pide el motivo (3–200 caracteres; queda en la bitácora) y cierra las sesiones de esa persona;
    **Reactivar** pide confirmación. A un administrador no se le ofrece la acción (y si se intentara, 403).
- **Usuarios activos por región:** barras; la región con más usuarios en marino, como el bosquejo.
- **Estado del clúster:** cada nodo con su rol (primario, réplica síncrona, réplica asíncrona) y si está al día, el
  retraso en KB o fuera de línea, y a qué hora se consultó (`GET /admin/cluster`, v1.10).
- **Catálogo de categorías:** las categorías como píldoras (las inactivas tachadas). **Nueva categoría**; tocar una
  abre su edición: renombrar, activar o desactivar, y el interruptor de cada **subcategoría**.
- **Ver indicadores** lleva a la otra pantalla.

### Si una pieza no responde

| Qué falla | Qué pasa |
|---|---|
| La analítica (MongoDB del HomeLab, 503) | Aviso arriba; usuarios activos y cumplimiento en "—"; las barras por región dicen "Sin datos de la analítica". Los usuarios, el clúster y el catálogo funcionan |
| El clúster (503: sin certificado de Patroni o ningún nodo responde) | Se ocultan la tarjeta y el indicador "Nodos en línea" (contrato §6.10) |
| Métricas o usuarios (lo esencial) | Pantalla de error con "Reintentar" |

## Indicadores (bosquejo 10)

`GET /admin/analitica` (v1.8): lo que el ETL del HomeLab dejó en MongoDB. Arriba: "Datos sintéticos", cuándo se
calculó, la próxima corrida y la versión y duración del ETL. Luego una tarjeta por indicador, con su pregunta, la
gráfica, el periodo y, si hace falta, la **nota** que explica por qué falta un grupo (todo grupo con menos de 5
usuarios se omite: k ≥ 5).

| Indicador | Gráfica | Cómo se dibuja |
|---|---|---|
| I1 Cumplimiento diario | `lineas` | El valor diario (claro) y el promedio de 7 días (marino), 90 días |
| I2 Rachas por categoría | `boxplot` | Una caja por categoría (q1–q3, la mediana marcada, bigotes de mínimo a máximo). Widget propio (`CustomPainter`) |
| I3 Usuarios activos por región | `barras` | Promedio diario de 7 días |
| I4 Efecto de la Escalera | `barras_agrupadas` | Antes y después de aceptar un micro-paso, por tipo y motivo |
| I5 Hábitos, ánimo y energía | `mapa_calor` | `MapaCalor` del Paso 2, con la leyenda "Asociación, no causa" |
| I6 Retención con cápsula | `barras_agrupadas` | Sin y con cápsula a 30, 60 y 90 días |
| I7 Metas y evidencia | `barras_apiladas` | Por subcategoría, cuántas metas son bajas, óptimas, altas, excesivas o sin referencia |
| I8 Retención y logros | `barras` | Con y sin logros en las primeras 2 semanas |

- Cada gráfica tiene su descripción para lectores de pantalla (por ejemplo, "Usuarios activos por región: MX
  Centro-Sur: 351.4, …").
- Colores: marino y azul claro, como los bosquejos; en I7, el verde del óptimo y los ámbar y naranja de las rachas.
  El rojo se queda para los errores (documento 04).
- Sin analítica (503), la pantalla lo explica y deja reintentar.

## Gráficas de Matplotlib en la app (30-nov, contrato v1.11)

El ETL ya dibujaba los 8 indicadores con **Matplotlib** (`backend/src/kaizen/reportes/graficas.py`, lineamiento de
Programación Python: "al menos tres gráficas con Matplotlib construidas con datos extraídos del propio sistema"), pero
esas PNG solo quedaban en el HomeLab, para el reporte técnico. Ahora también se ven en la app:

- **En "Indicadores"**, el selector **"Gráficas de la app | Matplotlib (servidor)"**. Con Matplotlib, cada tarjeta
  muestra la PNG del servidor (con su título, pregunta, ejes, fuente, periodo y "DATOS SINTÉTICOS"); tocarla la abre
  en grande con zoom (`InteractiveViewer`). A lo más dos por fila, porque traen texto chico.
- **La API** (`GET /admin/analitica/graficas/{I1…I8}`, nuevo) dibuja la PNG con **las mismas clases del ETL** y los
  datos del mismo panel que ya lee de MongoDB. No hizo falta tocar el HomeLab: Matplotlib ya estaba en las
  dependencias de la API. Se dibuja una vez por corrida del ETL y se guarda en memoria.
  - `graficas.py`: la figura se arma una vez (`figura`) y se guarda como archivo (`generar`, el ETL) o como PNG en
    memoria (`png`, la API). El pie acepta fechas en texto (las del panel ya vienen como `"2026-11-27"`).
- **En la app:** `AdminRepository.grafica(codigo)` (los bytes con `ClienteApi.getBytes`; un error en `problem+json`
  que llega en bytes se lee igual) e `IndicadoresViewModel.vista` / `imagen(codigo)` (cada PNG se pide una vez; si
  falla se vuelve a pedir; al recargar se olvidan).
- **Modo *fake*:** las PNG de `assets/graficas_demo/` son **las del Matplotlib del backend** dibujadas con los mismos
  datos de `analitica_demo.dart` (452 KB en total). Si cambian esos datos, se regeneran:
  `dart run tool/exportar_analitica_demo.dart > demo.json` y, en el backend,
  `kaizen.reportes.graficas.png(indicador)` por cada indicador del JSON.
- **Pruebas:** backend +19 (la API devuelve una PNG de verdad para cada tipo de gráfica, 403, 401, 404, 422 y 503;
  el servicio dibuja una vez por corrida); app: el repositorio API (bytes y errores en bytes), el *fake*, el
  ViewModel, 2 de widget (el selector, ampliar, regresar; la analítica caída) y la golden
  `admin_indicadores_matplotlib_escritorio`.

## Cambios respecto a los bosquejos

| Bosquejo | Ahora | Por qué |
|---|---|---|
| 09: 18 categorías | 5 categorías con 22 subcategorías | El catálogo con respaldo científico (27-nov) |
| 09: la acción "Editar" | "Suspender" o "Reactivar" | Es lo único que el admin puede cambiar de un usuario (no hay cambio de rol desde la app, §6.10) |
| 09: tarjetas de la misma altura | Alineadas arriba | El filtro de estado (`SegmentedButton`) no se deja medir con `IntrinsicHeight` |
| 10: I1 "Cumplimiento semanal" | Diario y promedio de 7 días | Es lo que calcula el ETL |
| 10: I5 por días de la semana | Por categoría: ánimo y energía | Es lo que calcula el Laboratorio (asociaciones por categoría) |
| 10: seis indicadores | Ocho (I7 e I8) | Se agregaron con el respaldo científico y los logros (contrato v1.7) |
| — | En web, con Admin, "Nuevo hábito" va solo con su ícono | Con 9 secciones no cabían a 1440 px y la pestaña Admin quedaba tapada |

## Datos

- **Repositorio** (`AdminRepository`, `_api` y `_fake`):
  - `analitica()` reemplaza al viejo `indicador(I1…I6)` (el endpoint `/admin/indicadores/{código}` del contrato v1.4
    ya no existe desde la v1.8);
  - `cluster()` (v1.10) y `actualizarSubcategoria()` son nuevos.
- **Modelos:**
  - `domain/models/analitica.dart` (nuevo, a mano y tolerante): `PanelAnalitica`, `ResumenAnalitica`,
    `RegionAnalitica`, `IndicadorAnalitica` (las series quedan como mapas: cada gráfica tiene sus campos),
    `CorridaEtl`, `EstadoCluster` y `NodoCluster`. Acepta campos faltantes, nulos y fechas como día o como instante.
  - `admin.dart`: `usuarios_activos`, `cumplimiento_global` y `racha_promedio` aceptan `null`, como manda la API
    de Angel cuando la analítica no responde (sin esto, el panel habría fallado contra la API real). Se quitó el
    modelo `Indicador`; `admin.g.dart` se regeneró solo para ese archivo.
- **Contra la API de Angel** (PRs #73 y #74, en `main`): las formas coinciden con la app. `/admin/cluster` responde
  503 hasta que Angel lo programe (el certificado ya está en nodo1): el panel oculta la tarjeta.
- **El *fake*** (`data/fake/analitica_demo.dart`): la misma forma que deja el ETL, con sus títulos, preguntas y ejes.
  Las cifras del resumen son las del ejemplo del contrato (la corrida del 28-nov sobre los datos sintéticos) y las
  series son de ejemplo y fijas, para que las pruebas y las capturas no cambien. Como la API, las métricas sacan de
  la analítica los usuarios activos y el cumplimiento, y dan `null` si está caída. `DatosDemo.clusterDisponible`
  simula el 503 del clúster.
- **Lo que no está en la app:** guardar la referencia científica de una subcategoría
  (`PUT /admin/subcategorias/{id}/referencia`) y editar los hábitos recomendados (`PUT /admin/recomendaciones/{clave}`).
  Exigen capturar rangos y fuentes con cuidado; se hacen con la API.

## Archivos

| Archivo | Qué |
|---|---|
| `ui/admin/view_models/panel_admin_viewmodel.dart` | Carga en paralelo (métricas, analítica, clúster, catálogo, usuarios); filtros y paginación; suspender, reactivar; catálogo |
| `ui/admin/view_models/indicadores_viewmodel.dart` | La analítica y los indicadores en orden |
| `ui/admin/widgets/pantalla_panel_admin.dart` | El panel (bosquejo 09) |
| `ui/admin/widgets/dialogos_admin.dart` | Suspender (motivo) y crear o editar una categoría con sus subcategorías |
| `ui/admin/widgets/pantalla_indicadores.dart` | Los indicadores (bosquejo 10) |
| `ui/admin/widgets/graficas_indicadores.dart` | Las seis gráficas (líneas, boxplot, barras, agrupadas, mapa de calor, apiladas) |
| `domain/models/analitica.dart`, `domain/models/admin.dart` (+ `.g.dart`) | Analítica, clúster y los nulos de las métricas |
| `data/repositories/admin/*.dart`, `data/fake/analitica_demo.dart`, `data/fake/datos_demo.dart` | Repositorio y *fake* |
| `routing/router.dart`, `ui/provisional/pantallas_provisionales.dart` | Las rutas reales; se borra la pantalla provisional (queda "No encontramos esa página") |
| `ui/core/adaptativo/shell_web.dart` | "Nuevo hábito" compacto cuando está Admin |
| `l10n/app_es.arb` | 92 textos nuevos |

## Pruebas

| Tipo | Archivo | Cuántas |
|---|---|---|
| Unitarias | `test/unit/admin/admin_viewmodels_test.dart` | 11 |
| Widget | `test/widget/admin/admin_test.dart` | 9 |
| Golden | `test/golden/admin_golden_test.dart` | 3 (`admin_panel_escritorio`, `admin_panel_web`, `admin_indicadores_escritorio`) |
| Integración | `integration_test/admin_test.dart` | 1 |
| Ajustes | `repositorios_api_test` (analítica, clúster, subcategoría), `repositorios_fake_test` (I1–I8, 503 de cada uno, subcategorías), `modelos_test` (nulos y lectura tolerante), `navegacion_test` (Admin abre el panel; el botón compacto en web) | — |

- **`admin_viewmodels_test` (11):** la carga completa (542, −3.5 %, 47 %, regiones de mayor a menor, 3 de 3, 50
  usuarios en páginas de 8); sin analítica; sin clúster; 403 a un usuario normal; filtros (LATAM 16, suspendidos 1,
  correo normalizado y solo exacto, páginas y volver a la primera al cambiar un filtro); suspender (422, 403, la fila
  cambia y el motivo se recorta); suspender y reactivar con el filtro puesto; catálogo (crear, 409, renombrar,
  desactivar, subcategoría); indicadores en orden, con la nota de I5; 503; una serie vacía no truena.
- **`admin_test` (9, widget):** el panel completo; sin analítica y sin clúster; suspender (motivo obligatorio, la
  fila cambia); reactivar y el admin sin acción; filtros, búsqueda exacta y paginación; catálogo (nombre repetido,
  crear, subcategoría y categoría); un usuario normal no llega; los 8 indicadores con la nota y la descripción para
  lectores de pantalla; sin analítica y reintentar.
- **`integration_test/admin_test.dart` (1):** entrar como admin → Admin en el riel → suspender con motivo → filtro
  Suspendidos → reactivar → crear categoría → indicadores I1 a I8.

**Resultado:**
- **Pruebas:** 874 de 874 en verde (820 sin goldens; +24), más las 14 de integración en Linux.
- **`flutter analyze`:** sin avisos.
- **Cobertura:** 97.2 % sin el código generado ni los datos de demo; ViewModels, 98.8 %; el módulo de admin (con la
  analítica y el repositorio), 97.4 %, con los dos ViewModels al 100 %.

## Cómo probarlo

Con `flutter run -d linux --dart-define=KAIZEN_FUENTE=fake`, como **admin** (`admin@kaizen.test`,
`KaizenDemo2026!`):

1. **Admin** en el riel: los 4 indicadores, la tabla, las barras por región, el clúster y el catálogo.
2. **Suspender** a `l***@kaizen.test` (prueba sin motivo); luego el filtro **Suspendidos** y **Reactivar**.
3. Busca `latam@kaizen.test` (exacto) y luego `latam@` (no encuentra: la búsqueda es solo exacta).
4. **Nueva categoría** "Salud" (ya existe) y "Música"; toca **Ejercicio** y apaga "Pasos".
5. **Ver indicadores:** los 8, con la nota de I5.
6. Entra como Daniela: Admin no aparece y `/admin` no abre.
