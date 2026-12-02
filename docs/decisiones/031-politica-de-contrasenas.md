# Decisión 031: Contraseñas de 18 a 128 caracteres sin reglas de composición

- **Estado:** Vigente · 25-nov-2026 (contrato v1.5)
- **Responsable:** Jesús Ángel Vázquez Sánchez

## Contexto

Las reglas de composición (mayúscula, número, símbolo) empujan a contraseñas predecibles; NIST SP 800-63B recomienda longitud y lista de contraseñas comunes.

## Alternativas consideradas

- Mínimo de 8 caracteres con reglas de composición.

## Decisión

Entre 18 y 128 caracteres, sin reglas de composición, distinta del correo y rechazando las contraseñas comunes. Se guardan con Argon2id. La app y la API validan lo mismo.

## Consecuencias

- Frases largas y fáciles de recordar.
- Acordado entre backend y app (contrato v1.5).
