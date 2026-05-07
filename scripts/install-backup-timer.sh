#!/usr/bin/env bash
# Install systemd backup timer on the lab host. Run with sudo locally on lab.
# Idempotent.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"

[ "$(id -u)" = "0" ] || { echo "FATAL: run with sudo (need to write /etc/systemd/system)" >&2; exit 1; }

echo "==> installing units to /etc/systemd/system/"
install -m 0644 "$REPO_DIR/scripts/systemd/smarthome-backup.service" /etc/systemd/system/smarthome-backup.service
install -m 0644 "$REPO_DIR/scripts/systemd/smarthome-backup.timer"   /etc/systemd/system/smarthome-backup.timer

echo "==> reload systemd"
systemctl daemon-reload

echo "==> enable + start timer"
systemctl enable --now smarthome-backup.timer

echo "==> status"
systemctl status smarthome-backup.timer --no-pager | head -10
echo
systemctl list-timers smarthome-backup.timer --no-pager

echo
echo "==> done. Run a backup right now to validate:"
echo "     sudo systemctl start smarthome-backup.service"
echo "     journalctl -u smarthome-backup.service -e --no-pager"
