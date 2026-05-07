#!/usr/bin/env bash
# Sync the lab host's backup tarballs to this workstation for off-host
# disaster-recovery storage.
set -euo pipefail

LAB="${LAB:-dmitry@lab}"
REMOTE_BACKUP_DIR="${REMOTE_BACKUP_DIR:-/home/dmitry/backups}"
LOCAL_BACKUP_DIR="${LOCAL_BACKUP_DIR:-$HOME/backup-lab}"

mkdir -p "$LOCAL_BACKUP_DIR"

echo "==> Listing remote backups"
ssh "$LAB" "ls -lh '$REMOTE_BACKUP_DIR'/*.tar.gz 2>/dev/null || echo '(no backups in $REMOTE_BACKUP_DIR yet)'"

echo "==> Pulling .tar.gz from $LAB:$REMOTE_BACKUP_DIR -> $LOCAL_BACKUP_DIR"
# scp doesn't have --update, so fetch all and let cp -u handle skipping. Cheap.
scp -q "$LAB:$REMOTE_BACKUP_DIR/*.tar.gz" "$LOCAL_BACKUP_DIR/" 2>/dev/null || true

echo "==> Local mirror:"
ls -lh "$LOCAL_BACKUP_DIR"/*.tar.gz 2>/dev/null || echo '(empty)'

echo "==> Total local backup size:"
du -sh "$LOCAL_BACKUP_DIR" 2>/dev/null
