# Decisión 023: Base local con drift y cola sin conexión

- **Estado:** Vigente · 26-nov-2026
- **Responsable:** Samuel Ignacio Rizo González

## Contexto

La app debe funcionar sin red y durante un failover (unos 25 s sin escrituras), y los lineamientos piden una base local (c.5).

## Alternativas consideradas

- `shared_preferences` o archivos JSON: sin transacciones ni consultas.
- Hive o Isar: no relacionales y con soporte web limitado.

## Decisión

drift (SQLite) en las seis plataformas, sobre WebAssembly en la web. "Guardar + encolar" es atómico. El id de cada check-in lo genera la app (UUID), así reenviar es idempotente. La cola se envía en lote al volver la red.

## Consecuencias

- Un check-in nunca se duplica aunque se reenvíe.
- La base local es caché: la verdad está en el servidor y en la web se borra al cerrar sesión.
