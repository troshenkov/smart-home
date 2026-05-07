#!/usr/bin/env bash
# Ad-hoc backup, triggered from a workstation. Snapshots every service's
# bind-mount data dir under /opt into a single timestamped tarball on the
# lab host (the timer-driven equivalent is `backup-local.sh`, which runs
# the same alpine container directly on lab via systemd).
#
# Why a throwaway alpine container instead of `tar` on the host: each
# service's /opt/<svc>/data tree is owned by the container-internal UID
# (e.g. mosquitto:mosquitto, node-red's `node` UID 1000-but-mapped, etc.).
# The deploy user can't read all of them without sudo. Running tar inside
# a container with /opt mounted ro gives us root-equivalent read access
# without granting the deploy user sudo on lab.
set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
if [ -f "$REPO_DIR/.env" ]; then
  set -a; . "$REPO_DIR/.env"; set +a
fi

LAB="${LAB:-$USER@lab}"
LAB_USER="${LAB_USER:-${LAB%%@*}}"
DATE="$(date +%Y-%m-%d_%H%M)"
REMOTE_BACKUP_DIR="${REMOTE_BACKUP_DIR:-/home/${LAB_USER}/backups}"

# Pin alpine by digest, same supply-chain reasoning as compose.yaml's
# images: tarballing your data is a sensitive operation, so we don't want
# Docker Hub silently swapping in a different alpine build between runs.
ALPINE='alpine@sha256:5b10f432ef3da1b8d4c7eb6c487f2f5a8f096bc91145e68878dd4a5019afde11'

ssh "$LAB" "mkdir -p '$REMOTE_BACKUP_DIR' && \
  docker run --rm \
    -v /opt:/opt:ro \
    -v '$REMOTE_BACKUP_DIR:/backup' \
    --entrypoint sh \
    $ALPINE -c \"\
      tar czf /backup/smart-home-$DATE.tar.gz -C /opt ha mqtt5 zb2mqtt node-red portainer && \
      chown \$(id -u $LAB_USER):\$(id -g $LAB_USER) /backup/smart-home-$DATE.tar.gz\" && \
  ls -lh '$REMOTE_BACKUP_DIR/smart-home-$DATE.tar.gz'"

echo "==> Backup created: $LAB:$REMOTE_BACKUP_DIR/smart-home-$DATE.tar.gz"
