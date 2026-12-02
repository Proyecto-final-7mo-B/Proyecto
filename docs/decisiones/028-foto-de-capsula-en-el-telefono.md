# Decisión 028: La foto de la cápsula se queda en el teléfono

- **Estado:** Vigente · 29-nov-2026
- **Responsable:** Jael Dantez Contreras Estrada

## Contexto

La cápsula admite una foto. Subirla obligaría a cifrar y guardar imágenes personales en el servidor.

## Alternativas consideradas

- Subir la foto cifrada a PostgreSQL: más datos sensibles y más almacenamiento.

## Decisión

La foto se guarda en la carpeta privada de la app; solo su ruta queda en la base local. El respaldo automático de Android está apagado. En escritorio y web no hay cámara: la cápsula lleva solo el mensaje.

## Consecuencias

- Minimización de datos (LFPDPPP).
- Si se borra la app o se cambia de teléfono, la foto se pierde; el mensaje cifrado sí se conserva en el servidor.
