#!/usr/bin/env bash
# One-time bootstrap on the lab host: create bind-mount directories and set ownership
# so that subsequent deploys don't need sudo. Run with sudo locally on the lab box.
set -euo pipefail

USER_NAME="${SUDO_USER:-dmitry}"
USER_UID="$(id -u "$USER_NAME")"
USER_GID="$(id -g "$USER_NAME")"

echo "==> Creating bind-mount directories under /opt"
mkdir -p \
  /opt/mqtt5/{config,data,log} \
  /opt/zb2mqtt/data \
  /opt/ha/config \
  /opt/node-red/data \
  /opt/portainer/data

echo "==> Setting ownership so $USER_NAME can deploy without sudo"
chown -R "$USER_UID:$USER_GID" \
  /opt/mqtt5 \
  /opt/zb2mqtt \
  /opt/node-red \
  /opt/portainer
# HA config has its own internal UIDs — leave HA's /config alone after first start

echo "==> Showing dialout GID — set DIALOUT_GID in .env to this value"
getent group dialout

echo "==> Showing Zigbee dongle stable path — set ZIGBEE_DONGLE in .env to this"
ls -la /dev/serial/by-id/ 2>/dev/null || echo "(no serial devices found — plug in your dongle)"

echo "==> Done. Now: cp .env.example .env, fill in real values, then ./scripts/deploy.sh"
