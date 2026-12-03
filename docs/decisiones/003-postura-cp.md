# Decisión 003: CP con `synchronous_mode_strict`; réplica síncrona elegida por Patroni

- **Estado:** Vigente · 2.ª entrega · verificada el 22-nov-2026
- **Responsable:** Jael Dantez Contreras Estrada

## Contexto

Una racha es una cuenta de días consecutivos: si dos primarios aceptaran escrituras durante una partición, al reconciliar se perderían check-ins o se duplicarían escalones de la Escalera.

## Alternativas consideradas

- Modo síncrono no estricto: ganaría disponibilidad con ambas réplicas caídas a costa de poder perder datos.
- Fijar la réplica síncrona: su caída detendría las escrituras.

## Decisión

Ante una partición se prefiere consistencia (CP; PC/EC en PACELC): etcd con quórum 2 de 3, `synchronous_mode` + `synchronous_mode_strict`, `synchronous_commit=on`, `ttl` 30 s y watchdog (Decisión 017). La réplica síncrona la elige Patroni (no se fija con `nosync`). La app compensa con una cola local de check-ins idempotentes.

## Consecuencias

- Un COMMIT confirmado existe en dos nodos; sin réplica síncrona, el primario deja de aceptar escrituras.
- Prueba de partición (22-nov-2026): 926 de 927 escrituras confirmadas = 926 filas, el nodo aislado se degradó solo, nunca hubo dos primarios; RTO 22-27 s (`infraestructura/05_postgresql_patroni/README.md`).
