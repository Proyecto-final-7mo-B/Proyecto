# Decisión 001: Shard key `usuario.region`

- **Estado:** Vigente · 1.ª entrega
- **Responsable:** Jael Dantez Contreras Estrada

## Contexto

El núcleo transaccional se fragmenta por zona geográfica del usuario. Se necesita una clave estable que no obligue a mover datos entre fragmentos durante la vida de la cuenta.

## Alternativas consideradas

- `region + usuario_id`: con 3 particiones no decide la ubicación; queda como segundo nivel si una región de México crece.

## Decisión

Fragmentación horizontal **primaria** de `usuario` por `region` (`MX-NORTE`, `MX-CENTRO-SUR`, `LATAM`) y fragmentación **derivada** de sus tablas hijas, con particiones `LIST`. La región se deriva al registrarse (del estado en México o del país en Latinoamérica); el estado no se guarda (minimización de datos). T6 impide cambiarla.

## Consecuencias

- Completitud, reconstrucción y disyunción garantizadas por la base (tipo `region_t` NOT NULL, predicados disjuntos, FK compuestas).
- Las consultas comunes leen solo su partición (poda verificada con EXPLAIN).
- La fragmentación organiza los datos pero no reparte la carga de escritura (todo va al primario).
