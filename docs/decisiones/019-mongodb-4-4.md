# Decisión 019: MongoDB 4.4 en el HomeLab

- **Estado:** Vigente · 21-nov-2026 · desvía la 2.ª entrega (decía mongo:7)
- **Responsable:** Jael Dantez Contreras Estrada

## Contexto

El HomeLab es un Pentium J3710 sin instrucciones AVX; MongoDB 5.0 y posteriores exigen AVX y no arrancan.

## Alternativas consideradas

- Mover el Nodo L a la laptop con contenedores: se prefirió un servidor dedicado, encendido siempre y separado de la estación de administración.

## Decisión

`mongo:4.4.30` (la última 4.4) con TLS obligatorio y un usuario por servicio; 27017 solo abierto a nodo1 por WireGuard.

## Consecuencias

- 4.4 ya no recibe parches del fabricante: exposición mínima (un solo origen, dentro de WireGuard).
- Dependabot ignora sus actualizaciones mayores y menores.
- Con otro hardware, migrar a una versión soportada.
