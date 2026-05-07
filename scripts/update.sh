#!/usr/bin/env bash
# Pull newest images and recreate the stack on the lab host.
# Take a backup first.
set -euo pipefail

LAB="${LAB:-dmitry@lab}"
REMOTE_DIR="${REMOTE_DIR:-/home/dmitry/smart-home}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

echo "==> Step 1/3: backup"
"$SCRIPT_DIR/backup.sh"

echo "==> Step 2/3: pull new images"
ssh "$LAB" "cd '$REMOTE_DIR' && docker compose pull"

echo "==> Step 3/3: recreate"
ssh -t "$LAB" "cd '$REMOTE_DIR' && docker compose up -d"

echo "==> Pruning dangling images"
ssh "$LAB" "docker image prune -f"

echo "==> Status:"
ssh "$LAB" "cd '$REMOTE_DIR' && docker compose ps"
