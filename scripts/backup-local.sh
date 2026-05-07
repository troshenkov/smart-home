#!/usr/bin/env bash
# Lab-side backup, intended to run from a systemd timer on the lab host
# (see scripts/systemd/smarthome-backup.{service,timer}). The workstation-
# triggered cousin is scripts/backup.sh — they produce identical tarballs.
#
# Why a container instead of plain tar: each /opt/<svc>/data dir is owned
# by container-internal UIDs the deploy user can't read directly. An
# alpine container with /opt mounted ro gives us read access to all of
# them without granting the deploy user sudo.
#
# Retention: keeps the most recent N tarballs (default 14, ≈ 14 weeks at
# the default weekly schedule). Override with KEEP=<n> in the environment.
set -euo pipefail

USER_NAME="${USER:-$(id -un)}"
BACKUP_DIR="${BACKUP_DIR:-/home/${USER_NAME}/backups}"
KEEP="${KEEP:-14}"
ALPINE='alpine@sha256:5b10f432ef3da1b8d4c7eb6c487f2f5a8f096bc91145e68878dd4a5019afde11'
DATE="$(date +%Y-%m-%d_%H%M)"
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
# `ls -1t` lists newest first; `tail -n +$((KEEP+1))` skips the first KEEP
# lines and yields everything older. Pipe each old file into rm. We use
# rm with `--` so any future filename starting with `-` can't be mistaken
# for a flag.
ls -1t "$BACKUP_DIR"/smart-home-*.tar.gz 2>/dev/null | tail -n +$((KEEP+1)) | while read -r old; do
  echo "  removing $old"
  rm -f -- "$old"
done

echo "==> remaining backups:"
ls -lh "$BACKUP_DIR"/smart-home-*.tar.gz 2>/dev/null | tail -5
