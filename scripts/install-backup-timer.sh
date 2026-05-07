#!/usr/bin/env bash
# Install the systemd timer that runs `backup-local.sh` weekly on lab.
# Copies the unit files into /etc/systemd/system/, reloads systemd, and
# enables+starts the timer. Run with sudo, locally on lab.
#
# Idempotent: re-running just overwrites the same units in place. The
# `--now` on `enable` makes systemd both enable on boot AND start the
# timer for the current session — so you don't need a separate
# `systemctl start` call to see it active immediately.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"

[ "$(id -u)" = "0" ] || { echo "FATAL: run with sudo (need to write /etc/systemd/system)" >&2; exit 1; }

# Resolve the invoking user (the one whose home holds /home/<user>/smart-home
# and /home/<user>/backups). Refuse to install as bare root since the unit's
# User=/Group= must point at a real, unprivileged account.
SVC_USER="${SUDO_USER:-}"
if [ -z "$SVC_USER" ] || [ "$SVC_USER" = "root" ]; then
  echo "FATAL: run as 'sudo ./scripts/install-backup-timer.sh' from your normal user." >&2
  exit 1
fi

echo "==> installing units to /etc/systemd/system/ (substituting __USER__ -> $SVC_USER)"
sed "s|__USER__|$SVC_USER|g" "$REPO_DIR/scripts/systemd/smarthome-backup.service" \
  > /etc/systemd/system/smarthome-backup.service
chmod 0644 /etc/systemd/system/smarthome-backup.service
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
