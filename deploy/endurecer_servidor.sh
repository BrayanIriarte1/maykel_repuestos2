#!/usr/bin/env bash
# Deja el backend corriendo con un usuario sin privilegios (maykel), escuchando
# solo en 127.0.0.1 (solo Nginx le habla) y con el sistema de archivos en
# solo lectura salvo la carpeta de fotos. También respalda las fotos a diario.
#
# Se puede ejecutar varias veces sin problema. Si el servicio no levanta con
# la configuración nueva, vuelve a la anterior automáticamente.
#   ssh root@servidor 'bash -s' < deploy/endurecer_servidor.sh
set -euo pipefail

B=/opt/maykel/backend
ENV="$B/.env"
DROPIN=/etc/systemd/system/maykel.service.d/seguridad.conf
CRON=/etc/cron.d/maykel

# 1. Usuario de sistema sin shell ni contraseña.
id maykel >/dev/null 2>&1 || useradd --system --home-dir /opt/maykel --no-create-home \
  --shell /usr/sbin/nologin maykel

# 2. Permisos: el código y los binarios siguen siendo de root (el servicio no
#    puede modificarse a sí mismo); solo las fotos son escribibles.
mkdir -p "$B/uploads"
chown -R maykel:maykel "$B/uploads"
find "$B/uploads" -type d -exec chmod 755 {} +
find "$B/uploads" -type f -exec chmod 644 {} +
chgrp maykel "$ENV"
chmod 640 "$ENV"
touch /var/log/maykel_sync.log
chown maykel:maykel /var/log/maykel_sync.log

# 3. Solo escuchar en localhost.
cp -p "$ENV" "$ENV.bak_$(date +%Y%m%d_%H%M)"
if grep -q '^BIND_HOST=' "$ENV"; then
  sed -i 's/^BIND_HOST=.*/BIND_HOST=127.0.0.1/' "$ENV"
else
  echo 'BIND_HOST=127.0.0.1' >> "$ENV"
fi

# 4. Servicio: usuario maykel + aislamiento de systemd.
mkdir -p "$(dirname "$DROPIN")"
[ -f "$DROPIN" ] && cp "$DROPIN" "$DROPIN.anterior"
cat > "$DROPIN" <<'EOF'
[Service]
User=maykel
Group=maykel
NoNewPrivileges=yes
PrivateTmp=yes
PrivateDevices=yes
ProtectSystem=strict
ProtectHome=yes
ReadWritePaths=/opt/maykel/backend/uploads /var/log/maykel_sync.log
ProtectKernelTunables=yes
ProtectKernelModules=yes
ProtectKernelLogs=yes
ProtectControlGroups=yes
ProtectClock=yes
ProtectHostname=yes
RestrictSUIDSGID=yes
RestrictNamespaces=yes
RestrictRealtime=yes
LockPersonality=yes
CapabilityBoundingSet=
AmbientCapabilities=
UMask=0027
EOF

# 5. Cron: la sincronización corre como maykel; las fotos se respaldan a diario.
cp -p "$CRON" "$CRON.anterior"
sed -i 's#^\(\*/30 \* \* \* \*\) root #\1 maykel #' "$CRON"
grep -q 'fotos_' "$CRON" || echo "15 3 * * * root tar -czf /opt/respaldos/fotos_\$(date +\%F).tar.gz -C $B uploads && find /opt/respaldos -name 'fotos_*.tar.gz' -mtime +14 -delete" >> "$CRON"

systemctl daemon-reload
systemctl restart maykel
sleep 5

if systemctl is-active --quiet maykel && python3 -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8080/api/health', timeout=5)"; then
  echo "OK: servicio activo como $(ps -o user= -p "$(systemctl show -p MainPID --value maykel)")"
  ss -tlnp | grep ':8080 ' || true
else
  echo "ERROR: el servicio no levantó; se vuelve a la configuración anterior" >&2
  journalctl -u maykel -n 20 --no-pager >&2 || true
  if [ -f "$DROPIN.anterior" ]; then mv "$DROPIN.anterior" "$DROPIN"; else rm -f "$DROPIN"; fi
  cp -p "$CRON.anterior" "$CRON"
  systemctl daemon-reload
  systemctl restart maykel
  exit 1
fi
