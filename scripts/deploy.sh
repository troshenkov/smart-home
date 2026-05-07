#!/usr/bin/env bash
# Push compose stack and configs to the lab host, then bring everything up.
#
# Workflow:
#   1. rsync (or tar-over-ssh fallback) the repo to $LAB:$REMOTE_DIR.
#   2. Push service config files (mosquitto.conf) into ${HOST_DATA_ROOT}/
#      where the container bind-mounts expect them.
#   3. Adopt any pre-existing containers with conflicting names so compose
#      can claim them.
#   4. `docker compose up -d` and print status.
#
# Idempotent: safe to re-run; compose only recreates services whose
# definitions actually changed.
set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"

if [ ! -f "$REPO_DIR/.env" ]; then
  echo "FATAL: $REPO_DIR/.env missing." >&2
  echo "  Run: cp .env.example .env && \$EDITOR .env" >&2
  exit 1
fi

# Pre-load .env: gives compose its container-env values (HOST_DATA_ROOT,
# MQTT_*, etc.) and the optional workstation overrides (LAB, REMOTE_DIR).
# `set -a` exports assignments so subshells (rsync, ssh) inherit them.
set -a; . "$REPO_DIR/.env"; set +a

# LAB selects the remote target. Default assumes the workstation user
# also exists on the lab host and ssh can reach it as "lab" (set up via
# ~/.ssh/config or DNS). Override per-invocation with
# `LAB=user@host ./scripts/...`, or set it in .env (preferred).
# LAB_USER is parsed out of LAB so the remote home path is right.
LAB="${LAB:-$USER@lab}"
LAB_USER="${LAB_USER:-${LAB%%@*}}"
REMOTE_DIR="${REMOTE_DIR:-/home/${LAB_USER}/smart-home}"
HOST_DATA_ROOT="${HOST_DATA_ROOT:-/opt}"

echo "==> Syncing repo to $LAB:$REMOTE_DIR"
# Prefer rsync (delta transfer, --delete keeps remote in sync with repo).
# Fall back to tar-over-ssh on minimal hosts where rsync isn't installed
# on either end. .git is excluded because the lab doesn't need history;
# backups/ and *.bak* are excluded so we never accidentally ship local
# tarballs back to the host that produced them.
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

# Push service config files into the host paths the container bind mounts
# expect. mosquitto reads /mosquitto/config/mosquitto.conf (mounted from
# ${HOST_DATA_ROOT}/mqtt5/config/), so the repo's edited copy needs to
# land there before `docker compose up` restarts the broker. The other
# services either generate their own runtime config (z2m, ha, node-red)
# or have none (portainer), so this step is mqtt5-only today.
#
# We do the copy via a one-shot alpine container instead of a plain `cp`
# because mosquitto's entrypoint chowns /mosquitto/* to mosquitto:mosquitto
# (uid 1883) on every start. After the broker has run once, the deploy
# user can no longer write to /opt/mqtt5/config/ — the alpine container
# runs as root and bypasses that. The chown back to 1883:1883 keeps
# mosquitto's permission expectations intact when it next restarts.
ALPINE='alpine@sha256:5b10f432ef3da1b8d4c7eb6c487f2f5a8f096bc91145e68878dd4a5019afde11'
echo "==> Pushing service configs to ${HOST_DATA_ROOT}/<svc>/config/"
ssh "$LAB" "mkdir -p '${HOST_DATA_ROOT}/mqtt5/config' && \
  docker run --rm \
    -v '${HOST_DATA_ROOT}/mqtt5/config:/dst' \
    -v '$REMOTE_DIR/config/mosquitto:/src:ro' \
    $ALPINE sh -c 'cp /src/mosquitto.conf /dst/mosquitto.conf && chown 1883:1883 /dst/mosquitto.conf && chmod 0644 /dst/mosquitto.conf'"

# If a container with one of our service names already exists but isn't
# managed by this compose project, compose refuses to claim it. Remove
# such strays first; leave already-compose-managed containers alone (compose
# handles their recreate-on-change). The label check distinguishes them:
# compose stamps `com.docker.compose.project=smarthome` on its containers.
echo "==> Removing any non-compose containers with matching names"
ssh "$LAB" "for c in mqtt5 zb2mqtt homeassistant nodered portainer; do
  proj=\$(docker inspect \$c --format '{{index .Config.Labels \"com.docker.compose.project\"}}' 2>/dev/null || true)
  if [ \"\$proj\" = smarthome ]; then
    echo \"  \$c already compose-managed, leaving for compose to handle\"
  else
    docker rm -f \$c >/dev/null 2>&1 && echo \"  removed unmanaged container: \$c\" || true
  fi
done"

echo "==> docker compose up -d"
ssh "$LAB" "cd '$REMOTE_DIR' && docker compose up -d"

echo "==> Status:"
ssh "$LAB" "cd '$REMOTE_DIR' && docker compose ps"
