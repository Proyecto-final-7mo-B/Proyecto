# Decisión 024: Desmarcar borra el check-in; eliminar reemplaza a archivar

- **Estado:** Vigente · 28-nov-2026 (contrato v1.9)
- **Responsable:** Jael Dantez Contreras Estrada

## Contexto

En las pruebas contra el servidor real, desmarcar mandaba `cumplido: false`, que la base interpreta como "no lo hice": gastaba el protector y rompía la racha.

## Alternativas consideradas

- Tratar `cumplido: false` como borrado: mezcla dos significados distintos.

## Decisión

Desmarcar es `DELETE` del registro (`sp_deshacer_checkin`); sin conexión viaja como `"deshacer": true` en el lote. Archivar se reemplaza por eliminar el hábito en cascada (los logros se quedan). Meta y frecuencia se pueden editar; en un hábito recomendado no cambian la subcategoría ni la unidad (KZ019).

## Consecuencias

- Contrato v1.9 aplicado en la base, la API y la app, con 33 pruebas SQL.
