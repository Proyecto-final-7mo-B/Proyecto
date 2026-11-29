#!/usr/bin/env bash
# Kaizen · instala una versión de la app web en nodo1. Se corre en nodo1 con sudo:
#   sudo bash instalar_web.sh /tmp/kaizen-web-<version>.tar.gz <version>
# Deja la versión en /var/www/kaizen-web/releases/<version>/ (root, solo lectura para Nginx), cambia el enlace
# `actual` de golpe (sin ventana a medio copiar) y conserva las 3 versiones más recientes para regresar.
# IA: asistido (Claude). Revisión: Jael Contreras. 29-nov-2026.
set -euo pipefail
paquete="$1"; version="$2"
[[ "$version" =~ ^[A-Za-z0-9._-]+$ ]] || { echo "versión inválida: $version" >&2; exit 1; }
base=/var/www/kaizen-web
destino="$base/releases/$version"
install -d -m 755 -o root -g root "$base" "$base/releases"
rm -rf "$destino.tmp"
install -d -m 755 -o root -g root "$destino.tmp"
tar -xzf "$paquete" -C "$destino.tmp" --no-same-owner
test -f "$destino.tmp/index.html" || { echo "el paquete no trae index.html" >&2; exit 1; }
chown -R root:root "$destino.tmp"
find "$destino.tmp" -type d -exec chmod 755 {} +
find "$destino.tmp" -type f -exec chmod 644 {} +
rm -rf "$destino"; mv "$destino.tmp" "$destino"
ln -sfn "releases/$version" "$base/actual.tmp" && mv -T "$base/actual.tmp" "$base/actual"
echo "$version $(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$base/VERSION"; chmod 644 "$base/VERSION"
# Conserva las 3 más recientes (la activa nunca se borra).
ls -1dt "$base"/releases/*/ | tail -n +4 | while read -r viejo; do
  [[ "$(readlink -f "$base/actual")" == "$(readlink -f "$viejo")" ]] || rm -rf "$viejo"
done
echo "instalada: $(cat "$base/VERSION")"
