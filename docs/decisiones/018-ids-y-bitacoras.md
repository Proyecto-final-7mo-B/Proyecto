# Decisión 018: Suricata en nodo1 y bitácoras centralizadas en el HomeLab

- **Estado:** Vigente · 22-nov-2026
- **Responsable:** Jael Dantez Contreras Estrada

## Contexto

nodo1 es el único equipo expuesto a Internet. 

## Alternativas consideradas

- Suricata en los tres nodos:por VM junto a PostgreSQL con 1 GB de `shared_buffers`, para nodos sin puertos expuestos.
- Bitácoras solo locales: quien obtenga root en una VM podría borrarlas.

## Decisión

Suricata 7 en nodo1 (`eth0` y `wg0`), perfil de detección bajo, ET Open + reglas propias. rsyslog de las tres VMs envía todo (sistema, SSH, sudo, auditd, pgAudit, Fail2ban, ufw, Suricata) al HomeLab por TCP dentro de WireGuard, con cola en disco; 90 días por equipo y día.

## Consecuencias

- Las bitácoras ya enviadas quedan fuera del alcance de un atacante en la VM.
- nodo2/3 sin IDS: sin puertos abiertos a Internet (nmap externo).
