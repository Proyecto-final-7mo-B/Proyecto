# Decisión 012: JWT firmado con EdDSA (Ed25519) y renovación rotativa

- **Estado:** Por revisar · 2.ª entrega
- **Responsable:** Jesús Ángel Vázquez Sánchez

## Contexto

La app necesita sesión en tres plataformas, y el token tiene que llevar la región (para ir directo a su fragmento) y el rol, sin que el cliente pueda alterarlos.

## Alternativas consideradas

- HS256 con secreto compartido: quien verifica también puede firmar.
- Sesiones en el servidor sin token: una consulta extra por petición.

## Decisión

Token de acceso de 15 min y de renovación de 7 días, ambos firmados con Ed25519 (`kid` en la cabecera). La renovación rota por familia: si alguien reusa un token ya rotado, se revoca toda la familia. En la web, el token de renovación solo vive en memoria.

## Consecuencias

- Firma con llave pública y privada (lineamiento d.5).
- Una cuenta suspendida no puede renovar (trigger en la base).
