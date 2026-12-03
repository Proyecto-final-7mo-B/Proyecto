# Decisión 029: Tareas programadas con systemd y un rol propio

- **Estado:** Vigente · 28-nov-2026
- **Responsable:** Jael Dantez Contreras Estrada

## Contexto

La Escalera diaria, la limpieza de sesiones, los logros semanales, la verificación de rachas y la creación de particiones deben correr solas.

## Alternativas consideradas

- Un planificador dentro de la API: corre una vez por proceso (2 *workers*) y depende de que la API esté arriba.

## Decisión

`kaizen-tarea@.service` con cinco temporizadores de systemd en nodo1 que ejecutan `python -m kaizen.tareas <tarea>` con el rol `kaizen_tareas`, que solo puede ejecutar cinco procedimientos.

## Consecuencias

- Cada tarea queda en el journal y en las bitácoras centralizadas.
- Mínimo privilegio: el rol no puede leer tablas.
