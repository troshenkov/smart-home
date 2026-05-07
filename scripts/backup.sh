#!/usr/bin/env bash
# Snapshot all bind-mount data dirs into a single timestamped tarball on the lab host.
# Uses an alpine container so we can read directories owned by container-internal UIDs.
set -euo pipefail

LAB="${LAB:-dmitry@lab}"
DATE="$(date +%Y-%m-%d_%H%M)"
REMOTE_BACKUP_DIR="${REMOTE_BACKUP_DIR:-/home/dmitry/backups}"

ssh "$LAB" "mkdir -p '$REMOTE_BACKUP_DIR' && \
  docker run --rm \
    -v /opt:/opt:ro \
    -v '$REMOTE_BACKUP_DIR:/backup' \
    --entrypoint sh \
    alpine -c \"\
      tar czf /backup/smart-home-$DATE.tar.gz -C /opt ha mqtt5 zb2mqtt node-red portainer && \
      chown \$(id -u dmitry):\$(id -g dmitry) /backup/smart-home-$DATE.tar.gz\" && \
  ls -lh '$REMOTE_BACKUP_DIR/smart-home-$DATE.tar.gz'"

echo "==> Backup created: $LAB:$REMOTE_BACKUP_DIR/smart-home-$DATE.tar.gz"
