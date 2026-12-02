# Decisión 014: Plan B como réplica en caliente

- **Estado:** Vigente · 21-nov-2026 · desvía la 2.ª entrega
- **Responsable:** Jael Dantez Contreras Estrada

## Contexto

La 2.ª entrega planteaba un perfil `planb` con Patroni en `standby_cluster` y etcd local. El HomeLab tiene 3.7 GB de RAM compartidos con MongoDB y el monitoreo.

## Alternativas consideradas

- Patroni `standby_cluster` + etcd local: más memoria de la disponible.
- Promoción automática entre sitios: sin un tercer árbitro podría producir dos primarios (contradice Decisión 003).

## Decisión

PostgreSQL 16 en contenedor (`127.0.0.1:5433`) que replica en streaming del primario vigente (TLS `verify-full` + certificado de cliente). Se promueve **a mano**.

## Consecuencias

- Sigue solo al nuevo primario tras un failover (verificado el 22-nov-2026).
- Promover es una decisión humana: antes se confirma que ningún nodo de Azure acepta escrituras.
