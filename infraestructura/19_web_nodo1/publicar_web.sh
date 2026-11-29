#!/usr/bin/env bash
# Kaizen · compila la app web y la publica en nodo1. Se corre desde la laptop, en repositorio_git/:
#   bash infraestructura/19_web_nodo1/publicar_web.sh            # versión = commit de HEAD (+ "-local" si hay cambios)
# Requiere el alias ssh `nodo1-proyecto` y sudo en nodo1.
# IA: asistido (Claude). Revisión: Jael Contreras. 29-nov-2026.
set -euo pipefail
raiz="$(git rev-parse --show-toplevel)"
version="$(git -C "$raiz" rev-parse --short HEAD)"
[[ -z "$(git -C "$raiz" status --porcelain -- app)" ]] || version="$version-local-$(date +%Y%m%d%H%M)"  # cambios sin commit
cd "$raiz/app"
# KAIZEN_FUENTE=api y la API de producción son los valores por omisión. --no-web-resources-cdn: CanvasKit sale del
# mismo dominio (la CSP no permite CDNs).
flutter build web --release --no-web-resources-cdn
paquete="$(mktemp -d)/kaizen-web-$version.tar.gz"
tar -czf "$paquete" -C build/web .
scp -q "$paquete" "$raiz/infraestructura/19_web_nodo1/instalar_web.sh" nodo1-proyecto:/tmp/
ssh nodo1-proyecto "sudo bash /tmp/instalar_web.sh /tmp/$(basename "$paquete") $version && rm -f /tmp/$(basename "$paquete") /tmp/instalar_web.sh"
echo "publicada: $version → https://proyecto-kaizen.northcentralus.cloudapp.azure.com/"
