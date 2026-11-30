# Paso 13a · Ajustes de las pruebas con nodo1 (contrato v1.9)

**Estado:** terminado · **Fecha:** 29-nov-2026 · **Contrato:** v1.9 (§3, §6.4, §6.5, §8) · **IA:** asistido (Claude), revisado por Samuel Rizo

Al probar la app contra la API de nodo1 (28-nov) salieron cuatro problemas:
- **Desmarcar rompía rachas.** Las de 59 y 31 días se perdieron en la prueba.
- **Al editar, la categoría "a veces sí y a veces no" se podía cambiar.**
- **Meta y frecuencia no se podían editar.**
- **"Archivar" no era lo que se esperaba:** debía ser "Eliminar".

La base ya tiene la v1.9 aplicada en el clúster (`sp_deshacer_checkin`, `sp_eliminar_habito`, `sp_cambiar_meta` y
KZ019). Este paso hace lo mismo en la app y en los *fakes*. Va encima del Paso 14.

## 1. Desmarcar = deshacer el check-in

- **Qué pasaba:** al desmarcar, la app mandaba `cumplido: false`, y para la base eso significa **"no lo hice"**.
  Gastaba el protector de la semana o rompía la racha.
- **Ahora:** desmarcar **borra** el check-in, el día vuelve a estar **pendiente** y la racha regresa a la de antes:
  - **Con red:** `DELETE /habitos/{habito_id}/registros/{id}`. Responde la racha vigente y es idempotente.
  - **Sin red:** se encola con el mismo mecanismo que marcar (guardar y encolar en una transacción, tabla
    `cola_pendientes`, `tipo = 'deshacer'`). Se borra el check-in de la copia local y el sincronizador lo manda en el
    lote como `{"id", "habito_id", "fecha", "deshacer": true}`, sin `cumplido`.
  - **Varios cambios el mismo día:** un solo pendiente por hábito y día; gana el último. Marcar y desmarcar sin red
    deja un solo "deshacer". Desmarcar y volver a marcar deja un solo check-in con un id nuevo.
  - **Si el servidor rechaza el "deshacer"** (por ejemplo, el hábito ya no existe): se quita de la cola y vuelve el
    check-in que había.
  - **Mientras el "deshacer" está en la cola:** la lista, el detalle y el historial del hábito ya muestran el día
    sin check-in, aunque el servidor aún no lo sepa.
- **Modelo:** `NuevoRegistro.deshacer(...)`. Su `toJson()` arma el elemento del lote y nunca manda `cumplido`.
- **En el *fake*:** como `sp_deshacer_checkin`, borra y recalcula la racha sin gastar el protector.

## 2. Editar un hábito

| | Recomendado (`recomendacion_id`) | Personalizado |
|---|---|---|
| Nombre, prioridad, intención, Escalera | Sí | Sí |
| **Meta y frecuencia** (antes, de solo lectura) | **Sí** | **Sí** |
| Categoría, subcategoría y unidad | **Solo lectura**, con la nota "Es un hábito recomendado: su categoría, subcategoría y unidad no cambian. Lo demás sí." | Sí, todas |

- **Por qué la categoría "a veces sí y a veces no":** al editar, el formulario solo ofrecía las categorías con alguna
  subcategoría que usara **la misma unidad**. En minutos había varias; en litros o pasos, solo la suya.
- **Ahora, en los personalizados:** salen todas las categorías.
  - Si la subcategoría nueva acepta la unidad, se conservan la unidad y la meta.
  - Si no, se propone su primera unidad permitida con la meta recomendada, igual que al crear.
- **Meta:**
  - el contador va al paso de la unidad y la etiqueta dice "Meta actual";
  - la evidencia y "Usar X" funcionan igual que al crear;
  - al cambiarla aparece "Al guardar, la meta nueva empieza un nivel de la Escalera desde hoy", porque la base abre un
    nivel nuevo con `sp_cambiar_meta`.
- **`PATCH`:** manda solo lo que cambió. Ahora también `meta` y `frecuencia`, y `unidad` cuando cambia la unidad o la
  subcategoría.
- **Error nuevo `habito-recomendado`** (409, KZ019): "Un hábito recomendado conserva su categoría, subcategoría y
  unidad." La app no lo provoca, porque los campos son de solo lectura, pero si llega lo muestra.
- **En el *fake*:**
  - KZ019 en los recomendados;
  - la meta valida el rango de la unidad (422), abre un nivel desde hoy (o corrige el de hoy) y expira la sugerencia
    pendiente;
  - la frecuencia se cambia y también expira la sugerencia.

## 3. Eliminar en lugar de archivar

- En **Editar hábito**, el botón rojo **Eliminar hábito** reemplaza a "Archivar hábito".
  - La confirmación dice: "Se borran su historial, su racha y su cápsula, y no se puede deshacer. Tus logros se
    quedan."
  - Al confirmar, llama a `DELETE /habitos/{id}` (204), avisa "Eliminaste Leer." y regresa a la lista, porque el
    detalle ya no existe.
- **Exige servidor**, igual que crear o editar: sin red, avisa y no borra nada.
- **Al eliminar, en el teléfono se quitan:**
  - su copia;
  - sus check-ins;
  - lo que tenía en la cola;
  - su recordatorio;
  - sus cápsulas, también de la lista guardada.

  La foto de una cápsula se queda en la carpeta privada.
- **Lista de Hábitos:** ya no tiene la pestaña "Archivados"; muestra solo los activos.
  - Un hábito archivado antes, por la API, ya no aparece. El contrato conserva `PATCH {"activo": false}` por
    compatibilidad.
  - El detalle de un archivado (si se llega por un enlace) sigue ofreciendo **Reactivar**.
- **En el *fake*:** como `sp_eliminar_habito`, borra el hábito, sus check-ins, niveles, sugerencias y cápsulas, y los
  logros se quedan.

## 4. Lo que no cambia en este paso

- **Calendario del mes en Hoy:** los colores salen de `GET /progreso?periodo=mes`. Llega con el PR #65 de Angel; con
  datos *fake* ya se ven.
- **Sesión de 15 minutos:** `/auth/renovar` y `/auth/salir` ya están en `main` (PR #63). Al desplegarlos en nodo1, la
  app renueva sola; se revisa contra la API.

## Archivos

| Archivo | Qué |
|---|---|
| `domain/models/registro.dart` | `NuevoRegistro.deshacer` y su JSON |
| `domain/models/habito.dart` | `CambiosHabito.meta` y `CambiosHabito.frecuencia` |
| `data/repositories/registros/*` | `deshacer` en la interfaz, la API (`DELETE`), el *fake*, la capa local (cola) y los avisos (replanifica) |
| `data/repositories/habitos/*` | `eliminar` en la interfaz, la API, el *fake* (cascada) y la capa local; el *fake* edita meta y frecuencia y da KZ019 |
| `data/services/base_local/almacen_local.dart` | "Deshacer" en la cola (`tipoDeshacer`); `conCheckinLocal` sin check-in; `borrarHabito`; `deshacer` (revertir) pasa a llamarse `revertir` |
| `data/services/api/errores_api.dart`, `ui/core/mensajes.dart` | `habito-recomendado` |
| `data/fake/datos_demo.dart` | La frecuencia de un hábito se puede cambiar |
| `ui/hoy/view_models/hoy_viewmodel.dart` | Desmarcar llama a `deshacer` |
| `ui/habitos/view_models/formulario_habito_viewmodel.dart` | Ver el desglose abajo |
| `ui/habitos/widgets/pantalla_formulario_habito.dart` | Frecuencia y meta editables, catálogo de solo lectura en los recomendados, "Meta actual" y **Eliminar hábito** |
| `ui/habitos/view_models/habitos_viewmodel.dart`, `ui/habitos/widgets/pantalla_habitos.dart` | Sin archivados |
| `ui/core/tema/iconos.dart`, `l10n/app_es.arb` | Ícono y textos |

**`formulario_habito_viewmodel.dart`:**
- `esRecomendado` y `catalogoEditable`;
- opciones de categoría y subcategoría sin el filtro por unidad;
- meta y frecuencia en `cambios`, y `metaCambio`;
- "Usar X" también al editar;
- comando `eliminar` (antes, `archivar`).

## Pruebas

| Tipo | Archivo | Cuántas | Qué cubren |
|---|---|---|---|
| Unitarias | `test/unit/registros/deshacer_test.dart` | 6 | Ver el desglose abajo |
| Unitarias | `test/unit/habitos/habitos_viewmodels_test.dart` | 5 nuevas y 4 ajustadas | Ver el desglose abajo |
| Unitarias | `hoy_viewmodel_test`, `repositorios_api_test`, `base_local_test`, `sin_conexion_test` | ajustes | Ver el desglose abajo |
| Widget | `test/widget/habitos/habitos_test.dart` | 1 nueva y 4 ajustadas | Ver el desglose abajo |
| Widget | `test/widget/hoy/pantalla_hoy_test.dart` | ajuste | Eliminar desde editar actualiza "N de M" al volver a Hoy |
| Golden | `habitos_lista_movil`, `habitos_editar_movil`, `shell_mediano` | regeneradas | La lista sin pestañas y el formulario con meta y frecuencia editables |
| Integración | `integration_test/ajustes_v1_9_test.dart` | 1 | Ver el desglose abajo |
| Integración | `integration_test/habitos_test.dart` | ajuste | Eliminar en lugar de archivar |

**Qué cubre cada una:**
- **`deshacer_test` (6):**
  - la API: `DELETE` con id codificado, y el elemento del lote sin `cumplido`;
  - marcar y deshacer deja la racha y el protector como estaban, y es idempotente;
  - sin red: el "deshacer" se encola, se ve pendiente, el servidor aún tiene el check-in y al volver la red se envía;
  - marcar y desmarcar sin red dejan un solo pendiente;
  - un "deshacer" rechazado vuelve a poner el check-in;
  - el historial no muestra el día desmarcado.
- **`habitos_viewmodels_test` (5 nuevas y 4 ajustadas):**
  - personalizado: todas las categorías; con la misma unidad la conserva, y con otra subcategoría propone su unidad;
  - meta y frecuencia van en el `PATCH` y la meta abre un nivel nuevo desde hoy;
  - "Usar X" al editar;
  - recomendado: catálogo fijo, los cambios se ignoran y la base da 409 si se fuerzan;
  - eliminar: la cascada; los logros se quedan; la copia local se borra; sin red no borra;
  - la lista sin archivados.
- **Ajustes en las demás pruebas:**
  - `hoy_viewmodel_test`: desmarcar borra (no manda `cumplido: false`), y marcar, desmarcar y marcar deja un solo
    registro;
  - `repositorios_api_test`: el `PATCH` con meta y frecuencia y el `DELETE /habitos/{id}`;
  - `base_local_test`: `revertir`;
  - `sin_conexion_test`: el doble del repositorio.
- **`habitos_test` (1 nueva y 4 ajustadas):**
  - la lista sin pestaña de archivados;
  - editar con meta y frecuencia, y el aviso del nivel nuevo;
  - el recomendado con su catálogo de solo lectura;
  - eliminar con confirmación y regreso a la lista;
  - cancelar no elimina.
- **`ajustes_v1_9_test` (1):** entrar → marcar y desmarcar "Leer" (la racha vuelve) → editar la meta (10 → 15 min,
  con nivel nuevo) y "N por semana" → eliminar "Leer" → Hoy cuenta 4. Pasa también con ventanas de 1000 × 560,
  700 × 480 y del tamaño de un teléfono.

**Resultado:**
- **Pruebas:** 798 de 798 en verde (755 sin goldens), más las 11 de integración en Linux.
- **`flutter analyze`:** sin avisos.
- **Cobertura:** 97.2 % sin el código generado ni los datos de demo; ViewModels, 98.5 %.

## Cómo probarlo

Con `flutter run -d linux --dart-define=KAIZEN_FUENTE=fake`, como Daniela (`KaizenDemo2026!`):

1. En **Hoy**, marca "Leer" (la racha sube) y desmárcalo: la racha vuelve a la de antes, no a 0.
2. Abre "Leer" → **Editar**: la meta y la frecuencia ya se pueden cambiar. Al subir la meta aparece el aviso del nivel
   nuevo. Cambia de categoría a Finanzas → Ahorro: la unidad pasa a la de esa subcategoría.
3. **Nuevo hábito → un recomendado → Crear**, y luego **Editar**: la categoría y la subcategoría salen de solo
   lectura con su explicación; la meta sí cambia.
4. **Editar → Eliminar hábito → Eliminar**: regresa a la lista y el hábito ya no está; Hoy cuenta uno menos.
5. Sin red (modo avión en el teléfono), desmarca un hábito: se ve pendiente al momento y se envía al volver la red.
