# Decisión 010: Firewall en dos capas: NSG + ufw

- **Estado:** Decidida · 1.ª entrega
- **Responsable:** Jael Dantez Contreras Estrada

## Contexto

Las VMs tienen IP pública. Un error de configuración dentro de una VM no debe bastar para exponer un servicio.

## Alternativas consideradas

- Opción A (solo ufw): una sola capa si se comete un error en la VM.

## Decisión

NSG de Azure como primera capa (solo 51820/udp y, en nodo1, 80/443) y ufw dentro de cada VM con reglas por IP de WireGuard (`infraestructura/02_firewall/`). En el HomeLab, zona propia de firewalld.

## Consecuencias

- Escaneo externo (22-nov-2026): solo 80/443 abiertos en nodo1; nada en nodo2/3.
