#!/usr/bin/env bash
# Mirror the lab host's backup tarballs to this workstation, so a host
# disk failure (or worse, a ransomware-style /opt wipe) doesn't take the
# backups with it. Run periodically — there's no harm in re-running, and
# this script is the off-host half of the backup story (the on-host half
# is `backup-local.sh`, driven by a systemd timer).
set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
if [ -f "$REPO_DIR/.env" ]; then
  set -a; . "$REPO_DIR/.env"; set +a
fi

LAB="${LAB:-$USER@lab}"
LAB_USER="${LAB_USER:-${LAB%%@*}}"
REMOTE_BACKUP_DIR="${REMOTE_BACKUP_DIR:-/home/${LAB_USER}/backups}"
LOCAL_BACKUP_DIR="${LOCAL_BACKUP_DIR:-$HOME/backup-lab}"

mkdir -p "$LOCAL_BACKUP_DIR"

echo "==> Listing remote backups"
ssh "$LAB" "ls -lh '$REMOTE_BACKUP_DIR'/*.tar.gz 2>/dev/null || echo '(no backups in $REMOTE_BACKUP_DIR yet)'"

echo "==> Pulling .tar.gz from $LAB:$REMOTE_BACKUP_DIR -> $LOCAL_BACKUP_DIR"
# scp lacks an --update / "skip-existing" mode, so we just re-fetch
# everything every run. Tarballs here are tens of MB, runs are infrequent,
# and scp will overwrite identical files in place — total cost is small.
# `|| true` swallows scp's non-zero exit when the glob matches no files
# yet (first run, or backups not produced this week); we surface that
# state via the local-mirror listing below instead of failing the script.
scp -q "$LAB:$REMOTE_BACKUP_DIR/*.tar.gz" "$LOCAL_BACKUP_DIR/" 2>/dev/null || true

echo "==> Local mirror:"
ls -lh "$LOCAL_BACKUP_DIR"/*.tar.gz 2>/dev/null || echo '(empty)'

echo "==> Total local backup size:"
du -sh "$LOCAL_BACKUP_DIR" 2>/dev/null
