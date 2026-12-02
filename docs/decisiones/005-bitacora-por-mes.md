# Decisión 005: Bitácora particionada por mes y sin FK

- **Estado:** Vigente · cambia la 1.ª entrega
- **Responsable:** Jael Dantez Contreras Estrada

## Contexto

La bitácora de auditoría debe registrar también intentos sin usuario válido y sobrevivir a la cancelación de cuentas.

## Alternativas consideradas

- Particionarla por región con FK: no registra intentos sin usuario y bloquea la cancelación de cuentas.

## Decisión

`bitacora_auditoria` particionada por mes, sin llaves foráneas hacia `usuario`; solo inserción (trigger T10).

## Consecuencias

- La retención se maneja quitando particiones mensuales completas.
