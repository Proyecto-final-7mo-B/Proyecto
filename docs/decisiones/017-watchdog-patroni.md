# Decisión 017: Watchdog de Patroni con softdog

- **Estado:** Vigente · 22-nov-2026
- **Responsable:** Jael Dantez Contreras Estrada

## Contexto

Si Patroni se cuelga siendo primario, PostgreSQL seguiría aceptando escrituras mientras otro nodo es elegido (riesgo R23).

## Alternativas consideradas

- Sin watchdog: depende de que el proceso colgado no escriba.
- Watchdog de hardware: las VMs de Azure no exponen uno.

## Decisión

`softdog` al arrancar, `/dev/watchdog` para `postgres`, `watchdog: mode: automatic` (25 s, margen 5 s): el núcleo reinicia la VM antes de que venza el liderazgo (30 s).

## Consecuencias

- Probado congelando Patroni y PostgreSQL: la VM se reinició en ~22 s y nunca hubo dos primarios.
