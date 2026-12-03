# Decisión 030: Avisos locales adaptativos, sin push del servidor

- **Estado:** Vigente · 26-nov-2026
- **Responsable:** Samuel Ignacio Rizo González

## Contexto

El profesor sugirió notificaciones al estilo de Duolingo. Las notificaciones push requieren un servicio externo (Firebase) y datos del dispositivo en el servidor.

## Alternativas consideradas

- Firebase Cloud Messaging: otro proveedor, otra llave y datos fuera de la infraestructura propia.

## Decisión

Avisos locales con `flutter_local_notifications`: un recordatorio por hábito, un aviso de racha en riesgo y la sección "Mis avisos". Se adaptan a la hora en que el usuario suele cumplir.

## Consecuencias

- Sin dependencias externas ni identificadores del dispositivo en el servidor.
- Solo en el teléfono: el escritorio y la web no los programan.
