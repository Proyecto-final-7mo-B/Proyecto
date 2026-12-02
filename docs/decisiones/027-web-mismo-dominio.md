# Decisión 027: App web en el mismo dominio que la API

- **Estado:** Vigente · 29-nov-2026
- **Responsable:** Jael Dantez Contreras Estrada

## Contexto

La web debe consumir la API con seguridad entre orígenes (lineamiento e.1), y la base local de la web usa OPFS, que exige aislamiento de origen.

## Alternativas consideradas

- Un subdominio aparte con CORS abierto al origen web.

## Decisión

La web se publica en la raíz del mismo dominio que la API, detrás de Nginx: no hace falta CORS. Lleva CSP propia (`'self'`, `'wasm-unsafe-eval'`), COOP/COEP/CORP y una carpeta por versión con un enlace `actual` para regresar.

## Consecuencias

- Sin CORS no hay orígenes que configurar ni errores de preflight.
- Regresar a una versión anterior es cambiar un enlace.
