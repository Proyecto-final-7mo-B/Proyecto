# Decisión 002: Un clúster Patroni + particionamiento declarativo

- **Estado:** Vigente · 1.ª entrega
- **Responsable:** Jael Dantez Contreras Estrada

## Contexto

Hay tres VMs en la misma región de Azure. PostgreSQL no elige primario por sí solo.

## Alternativas consideradas

- Un clúster Patroni por región sobre las mismas 3 VMs: 9 PostgreSQL en 3 VMs, más configuración sin agregar máquinas.
- Citus + Patroni: cada coordinador y worker requiere su propia alta disponibilidad; más nodos de los disponibles.
- Particiones sin Patroni: sin elección automática de primario.

## Decisión

Un solo clúster Patroni de tres nodos (un primario, dos réplicas) con etcd de 3 miembros; la fragmentación se hace dentro de la misma base con particionamiento declarativo. Cada fragmento existe en los tres nodos y la asignación se expresa por rol (primario vigente / réplica).

## Consecuencias

- La API escribe en el primario vigente (`target_session_attrs=read-write`); el ETL lee de una réplica.
- Factor de replicación 3.
