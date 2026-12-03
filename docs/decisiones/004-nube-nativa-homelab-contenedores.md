# Decisión 004: Servicios nativos en la nube; contenedores en el HomeLab

- **Estado:** Vigente · 2.ª entrega
- **Responsable:** Jael Dantez Contreras Estrada

## Contexto

Los Lineamientos piden contenedores con un archivo de composición. En las VMs ya estaban instalados y endurecidos PostgreSQL, Patroni y etcd como servicios del sistema.

## Alternativas consideradas

- Todo en contenedores: más capas (red, volúmenes, reinicios) que depurar en el failover en vivo, sin beneficio con un servicio por VM.

## Decisión

En la nube el clúster corre de forma nativa; en el HomeLab todo corre en contenedores (`infraestructura/12_homelab/`). La configuración de las VMs se versiona como documentos sin secretos en `infraestructura/` (uno por tecnología) y el esquema en `db/`.

## Consecuencias

- Desviaciones posteriores del plan del HomeLab: Decisión 019 (MongoDB 4.4) y Decisión 014 (plan B como réplica en caliente).
