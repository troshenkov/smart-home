#!/usr/bin/env bash
# Push compose stack and configs to the lab host, then bring everything up.
# Idempotent. Safe to re-run.
set -euo pipefail

LAB="${LAB:-dmitry@lab}"
REMOTE_DIR="${REMOTE_DIR:-/home/dmitry/smart-home}"
REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"

[ -f "$REPO_DIR/.env" ] || {
  echo "FATAL: $REPO_DIR/.env missing. Run: cp .env.example .env && \$EDITOR .env" >&2
  exit 1
}

echo "==> Syncing repo to $LAB:$REMOTE_DIR"
rsync -av --delete \
  --exclude='.git/' \
  --exclude='backups/' \
  --exclude='*.bak*' \
  "$REPO_DIR/" "$LAB:$REMOTE_DIR/"

echo "==> Installing mosquitto.conf into /opt/mqtt5/config (requires writable dir; run init-host.sh once)"
ssh "$LAB" "install -m 0644 '$REMOTE_DIR/config/mosquitto/mosquitto.conf' /opt/mqtt5/config/mosquitto.conf"

echo "==> docker compose pull && up -d"
ssh -t "$LAB" "cd '$REMOTE_DIR' && docker compose pull && docker compose up -d"

echo "==> Status:"
ssh "$LAB" "cd '$REMOTE_DIR' && docker compose ps"
