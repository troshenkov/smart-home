#!/usr/bin/env bash
# Lab-side backup, intended to run from a systemd timer on the lab host.
# Uses an alpine container as root-equivalent reader of /opt/* dirs that
# are owned by container-internal UIDs.
# Retention: keeps the most recent N tarballs (default 14).
set -euo pipefail

BACKUP_DIR="${BACKUP_DIR:-/home/dmitry/backups}"
KEEP="${KEEP:-14}"
ALPINE='alpine@sha256:5b10f432ef3da1b8d4c7eb6c487f2f5a8f096bc91145e68878dd4a5019afde11'
DATE="$(date +%Y-%m-%d_%H%M)"
USER_NAME="${USER:-dmitry}"
USER_UID="$(id -u "$USER_NAME")"
USER_GID="$(id -g "$USER_NAME")"

mkdir -p "$BACKUP_DIR"

echo "==> taking backup -> $BACKUP_DIR/smart-home-$DATE.tar.gz"
docker run --rm \
  -v /opt:/opt:ro \
  -v "$BACKUP_DIR:/backup" \
  --entrypoint sh \
  "$ALPINE" -c "tar czf /backup/smart-home-$DATE.tar.gz -C /opt ha mqtt5 zb2mqtt node-red portainer && chown $USER_UID:$USER_GID /backup/smart-home-$DATE.tar.gz"

ls -lh "$BACKUP_DIR/smart-home-$DATE.tar.gz"

echo "==> retention: keep last $KEEP"
ls -1t "$BACKUP_DIR"/smart-home-*.tar.gz 2>/dev/null | tail -n +$((KEEP+1)) | while read -r old; do
  echo "  removing $old"
  rm -f -- "$old"
done

echo "==> remaining backups:"
ls -lh "$BACKUP_DIR"/smart-home-*.tar.gz 2>/dev/null | tail -5
