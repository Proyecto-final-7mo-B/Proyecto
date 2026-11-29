#!/usr/bin/env bash
# Kaizen · instala (o actualiza) la API en nodo1. Se puede correr varias veces.
# Uso (en nodo1, como root):  bash instalar.sh /tmp/kaizen-backend-<commit>.tar.gz <commit>
#   El tar sale de:  git archive --format=tar.gz -o kaizen-backend-<commit>.tar.gz <commit> backend
# IA: asistido (Claude). Revisión: Jael Contreras.
set -euo pipefail
# nodo1 está endurecido con umask 027: el código y el venv deben ser legibles por el usuario kaizen
umask 022
TAR=$1
COMMIT=$2
BASE=/opt/kaizen/api
REL=$BASE/releases/$COMMIT

# 1. Paquete para entornos virtuales y usuario de sistema sin login
dpkg -s python3.12-venv >/dev/null 2>&1 || apt-get install -y -qq python3.12-venv
id kaizen >/dev/null 2>&1 || useradd --system --home-dir /opt/kaizen --shell /usr/sbin/nologin kaizen

# 2. Código del commit, de solo lectura y propiedad de root
install -d -m 755 -o root -g root /opt/kaizen $BASE $BASE/releases
rm -rf "$REL" && install -d -m 755 "$REL"
tar -xzf "$TAR" -C "$REL" --strip-components=1 backend
chown -R root:root "$REL"

# 3. Entorno virtual nuevo por versión, con las dependencias fijadas con hash (igual que en el CI)
python3.12 -m venv "$REL/venv"
"$REL/venv/bin/pip" install -q --disable-pip-version-check --require-hashes -r "$REL/requirements/base.txt"
"$REL/venv/bin/pip" install -q --disable-pip-version-check --no-deps "$REL"

# 4. La versión activa: enlaces simbólicos (regresar a otra versión = cambiar el enlace y reiniciar)
ln -sfn "$REL/venv" $BASE/venv
ln -sfn "$REL" $BASE/actual
echo "$COMMIT $(date -u +%FT%TZ)" > $BASE/VERSION && chmod 644 $BASE/VERSION

# 5. El proceso lee la CA (no los secretos): /etc/kaizen pasa a root:kaizen 750; api.env sigue root 600
chgrp kaizen /etc/kaizen && chmod 750 /etc/kaizen
chmod 644 /etc/kaizen/ca.crt
chmod 600 /etc/kaizen/api.env /etc/kaizen/tareas.env
