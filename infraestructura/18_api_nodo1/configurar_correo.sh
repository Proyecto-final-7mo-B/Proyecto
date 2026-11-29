#!/usr/bin/env bash
# Kaizen · configura el correo de "recuperar contraseña" en nodo1 (Gmail del proyecto, contraseña de aplicación).
# Se corre en nodo1, en una terminal interactiva:   sudo bash configurar_correo.sh
# Pide el correo y la contraseña de aplicación (sin mostrarla), respalda /etc/kaizen/api.env, escribe las
# variables KAIZEN_SMTP_* y reinicia la API. La contraseña no queda en el historial ni en la pantalla.
# IA: asistido (Claude). Revisión: Jael Contreras. 29-nov-2026.
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Córrelo con sudo." >&2; exit 1; }
env=/etc/kaizen/api.env
read -rp "Correo de Gmail del proyecto: " correo
[[ "$correo" =~ ^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$ ]] || { echo "Correo no válido." >&2; exit 1; }
read -rsp "Contraseña de aplicación (16 letras; los espacios no importan): " clave; echo
clave="${clave// /}"
[[ "$clave" =~ ^[A-Za-z]{16}$ ]] || { echo "Se esperan 16 letras (la contraseña de aplicación de Google)." >&2; exit 1; }
copia="$env.antes-correo-$(date +%Y%m%d%H%M)"
cp -a "$env" "$copia"
# Quita una configuración de correo anterior (si la hubiera) y agrega la nueva.
sed -i '/^KAIZEN_SMTP_/d; /^# --- Correo de recuperación/d' "$env"
{
  echo ""
  echo "# --- Correo de recuperación (Gmail del proyecto, contraseña de aplicación). $(date +%d-%m-%Y)"
  echo "KAIZEN_SMTP_HOST=smtp.gmail.com"
  echo "KAIZEN_SMTP_PUERTO=587"
  echo "KAIZEN_SMTP_TLS=starttls"
  echo "KAIZEN_SMTP_USUARIO=$correo"
  echo "KAIZEN_SMTP_CONTRASENA=$clave"
  echo "KAIZEN_SMTP_REMITENTE=\"Kaizen <$correo>\""
} >> "$env"
chmod 600 "$env"; chown root:root "$env"
unset clave
systemctl restart kaizen-api
sleep 4
if curl -fsS http://127.0.0.1:8000/api/v1/salud >/dev/null; then
  echo "Listo: API reiniciada con el correo $correo. Copia anterior: $copia"
else
  echo "La API no respondió: se regresa la configuración anterior." >&2
  cp -a "$copia" "$env"; systemctl restart kaizen-api; exit 1
fi
