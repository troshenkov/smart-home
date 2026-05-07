#!/usr/bin/env bash
# Update workflow: take a backup, pull new images, recreate the stack.
# Backup first is non-negotiable — image upgrades occasionally migrate
# on-disk schema (HA does this on majors), and a rollback is only viable
# if you have a tarball from before the change.
#
# Note: this script obeys the digest pins in compose.yaml, so `compose
# pull` only fetches what's actually pinned. To pull a NEWER version you
# must edit the digest in compose.yaml first; see that file's top
# comment for the procedure.
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd)"

# Workstation-side overrides from .env (see scripts/deploy.sh for rationale).
if [ -f "$REPO_DIR/.env" ]; then
  set -a; . "$REPO_DIR/.env"; set +a
fi

LAB="${LAB:-$USER@lab}"
LAB_USER="${LAB_USER:-${LAB%%@*}}"
REMOTE_DIR="${REMOTE_DIR:-/home/${LAB_USER}/smart-home}"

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
