#!/usr/bin/env bash
# One-time bootstrap on the lab host. Creates the bind-mount directories
# under /opt that compose binds into each container, hands them to the
# unprivileged deploy user so subsequent `deploy.sh` runs don't need sudo,
# and prints the two host-specific values you need to copy into .env.
#
# Run with sudo, locally on the lab box (NOT over ssh from a workstation):
#     sudo ./scripts/init-host.sh
set -euo pipefail

# Resolve the real user even when invoked via sudo. SUDO_USER is set by
# sudo to the original caller. If the script is somehow run as a bare
# `root` shell (no sudo), bail rather than guessing — the chowns below
# would otherwise hand /opt to root, which defeats the purpose.
USER_NAME="${SUDO_USER:-}"
if [ -z "$USER_NAME" ] || [ "$USER_NAME" = "root" ]; then
  echo "FATAL: run as 'sudo ./scripts/init-host.sh' from your normal user, not as root directly." >&2
  exit 1
fi
USER_UID="$(id -u "$USER_NAME")"
USER_GID="$(id -g "$USER_NAME")"

# /opt/<svc>/* layout matches each container's bind mounts in compose.yaml.
# Mosquitto gets the explicit config/data/log split because it produces all
# three (config holds the bootstrapped passwd_file; data holds the persistence
# DB; log holds rotated text logs). The other services either own the
# whole tree themselves (ha, z2m) or only need a single data dir.
echo "==> Creating bind-mount directories under /opt"
mkdir -p \
  /opt/mqtt5/{config,data,log} \
  /opt/zb2mqtt/data \
  /opt/ha/config \
  /opt/node-red/data \
  /opt/portainer/data

# Hand ownership to the deploy user so rsync from the workstation can
# write here without sudo. We deliberately SKIP /opt/ha — Home Assistant
# initializes /config on first start with its own internal UIDs and gets
# upset if the tree is pre-chowned to a host user.
echo "==> Setting ownership so $USER_NAME can deploy without sudo"
chown -R "$USER_UID:$USER_GID" \
  /opt/mqtt5 \
  /opt/zb2mqtt \
  /opt/node-red \
  /opt/portainer

# Print the two values you'll need to fill into .env on your workstation.
# DIALOUT_GID: the host's numeric GID for the `dialout` group; z2m's
# container user must be added to this GID to read /dev/ttyUSB0. Differs
# across distros (Debian: 20, RHEL/Fedora: 18, Arch: 986).
echo "==> Showing dialout GID — set DIALOUT_GID in .env to this value"
getent group dialout

# ZIGBEE_DONGLE: the by-id symlink for the Zigbee adapter, e.g.
# /dev/serial/by-id/usb-ITead_Sonoff_Zigbee_3.0_USB_Dongle_Plus_<serial>-if00-port0
# Use the by-id path (not /dev/ttyUSBn), since the latter changes when
# other USB serial devices are plugged in or after a kernel module reload.
echo "==> Showing Zigbee dongle stable path — set ZIGBEE_DONGLE in .env to this"
ls -la /dev/serial/by-id/ 2>/dev/null || echo "(no serial devices found — plug in your dongle)"

echo "==> Done. Now: cp .env.example .env, fill in real values, then ./scripts/deploy.sh"
