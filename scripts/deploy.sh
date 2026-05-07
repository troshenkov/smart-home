#!/usr/bin/env bash
# Push compose stack and configs to the lab host, then bring everything up.
# Idempotent. Safe to re-run.
set -euo pipefail

LAB="${LAB:-dmitry@lab}"
REMOTE_DIR="${REMOTE_DIR:-/home/dmitry/smart-home}"
REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"

if [ ! -f "$REPO_DIR/.env" ]; then
  if [ -f "$REPO_DIR/.env.age" ] && command -v age >/dev/null && [ -f "$HOME/.config/sops/age/keys.txt" ]; then
    echo "==> .env missing, decrypting .env.age with age"
    age -d -i "$HOME/.config/sops/age/keys.txt" "$REPO_DIR/.env.age" > "$REPO_DIR/.env"
    chmod 0600 "$REPO_DIR/.env"
  else
    echo "FATAL: $REPO_DIR/.env missing and cannot decrypt .env.age." >&2
    echo "  Either: cp .env.example .env && \$EDITOR .env" >&2
    echo "  Or: install age, restore ~/.config/sops/age/keys.txt, then re-run." >&2
    exit 1
  fi
fi

echo "==> Syncing repo to $LAB:$REMOTE_DIR"
if command -v rsync >/dev/null && ssh "$LAB" 'command -v rsync >/dev/null'; then
  rsync -av --delete \
    --exclude='.git/' \
    --exclude='backups/' \
    --exclude='*.bak*' \
    "$REPO_DIR/" "$LAB:$REMOTE_DIR/"
else
  echo "  rsync unavailable — falling back to tar over ssh"
  ssh "$LAB" "mkdir -p '$REMOTE_DIR'"
  tar -C "$REPO_DIR" --exclude='.git' --exclude='backups' --exclude='*.bak*' -czf - . \
    | ssh "$LAB" "tar -C '$REMOTE_DIR' -xzf -"
fi

echo "==> Removing pre-compose containers (no-op if already managed by compose)"
ssh "$LAB" "for c in mqtt5 zb2mqtt homeassistant nodered portainer; do
  proj=\$(docker inspect \$c --format '{{index .Config.Labels \"com.docker.compose.project\"}}' 2>/dev/null || true)
  if [ \"\$proj\" = smarthome ]; then
    echo \"  \$c already compose-managed, leaving for compose to handle\"
  else
    docker rm -f \$c >/dev/null 2>&1 && echo \"  removed legacy container: \$c\" || true
  fi
done"

echo "==> docker compose up -d"
ssh "$LAB" "cd '$REMOTE_DIR' && docker compose up -d"

echo "==> Status:"
ssh "$LAB" "cd '$REMOTE_DIR' && docker compose ps"
