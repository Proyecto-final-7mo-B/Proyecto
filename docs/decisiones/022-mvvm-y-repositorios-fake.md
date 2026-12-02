# Decisión 022: MVVM con repositorios intercambiables en la app

- **Estado:** Vigente · 24-nov-2026
- **Responsable:** Samuel Ignacio Rizo González

## Contexto

La app debía avanzar sin esperar al backend, separar lógica, datos e interfaz (lineamiento c.3) y probarse sin red.

## Alternativas consideradas

- BLoC: más código de ceremonia para el tamaño del equipo.
- Lógica dentro de los widgets: no se puede probar ni reutilizar.

## Decisión

MVVM, la arquitectura recomendada por la guía oficial de Flutter: Vista → ViewModel (`ChangeNotifier`, comandos) → Repositorio (interfaz con implementación API o *fake*) → Servicios. Se elige con `--dart-define=KAIZEN_FUENTE=fake|api`.

## Consecuencias

- Los repositorios *fake* imitan las reglas de la base (deshacer, eliminar, KZ019, nulos de progreso).
- Más de 870 pruebas sin red; cobertura cercana a 97 %.
