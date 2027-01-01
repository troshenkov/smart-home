#!/usr/bin/env bash
# Email alert for the disk of the lab server, through a Better Stack heartbeat.
#
#   sudo bash install-disk-alert.sh
#
# Needs disk-watch.sh and its timer on the server already; they are not part of this repository.
# disk-watch (timer, every 6 hours) cleans at 90%. If that is not enough it calls WEBHOOK_URL,
# which this sets to the heartbeat's "/fail" address: Better Stack emails at once.
# After every good run the heartbeat gets a normal ping, so a timer that stops, or a server
# that is off, is noticed too.
#
# First create the heartbeat in Better Stack: name "Lab disk", every 6 hours, grace 1 hour, email on.
# The script asks for its URL. The URL works like a password: it is not shown, and is stored only
# in /etc/disk-watch.conf (mode 600).
#
# The test uses the real alert path in dry-run mode: nothing is cleaned. Safe to run again.
set -euo pipefail

CONF=/etc/disk-watch.conf
WATCH=/usr/local/sbin/disk-watch.sh
PING=/usr/local/sbin/disk-watch-ok.sh
DROPIN=/etc/systemd/system/disk-watch.service.d/heartbeat.conf

[[ $EUID -eq 0 ]] || { echo "Run with sudo." >&2; exit 1; }
[[ -x "$WATCH" ]] || { echo "$WATCH is not installed." >&2; exit 1; }

# Ask until it is a heartbeat URL. Say what was wrong without showing what was pasted.
while true; do
  read -rsp "Paste the Lab disk address from Better Stack, then press Enter (it stays hidden): " url || { echo; echo "Stopped. Nothing changed."; exit 1; }
  echo
  url="${url//[[:space:]]/}"; url="${url%/}"
  [[ "$url" =~ ^https://[A-Za-z0-9./_-]+/heartbeat/[A-Za-z0-9_-]+$ ]] && break
  if [[ -z "$url" ]]; then echo "  Nothing was pasted. Try again."
  elif [[ "$url" != https://* ]]; then echo "  That was other text (${#url} characters), not an address. Copy the address in Better Stack first, then paste again."
  else echo "  That is a web address, but not the right one. It must contain /api/v1/heartbeat/ and a long code. Try again."
  fi
done
echo "Address accepted."

# Keep the other settings (JOURNAL_MAX), replace only our two lines.
umask 077
tmp="$(mktemp "${CONF}.XXXXXX")"
trap 'rm -f "$tmp"' EXIT
[[ ! -f "$CONF" ]] || grep -vE '^(HEARTBEAT_URL|WEBHOOK_URL)=' "$CONF" > "$tmp" || true
printf 'HEARTBEAT_URL=%s\nWEBHOOK_URL=%s/fail\n' "$url" "$url" >> "$tmp"
mv "$tmp" "$CONF"

cat > "$PING" <<'SH'
#!/usr/bin/env bash
# Good ping after a disk-watch run that did not fail. Installed by install-disk-alert.sh.
source /etc/disk-watch.conf
[[ -n "${HEARTBEAT_URL:-}" ]] || exit 0
# The URL goes in through stdin, so it is not visible in the process list.
printf 'url = "%s"\n' "$HEARTBEAT_URL" | curl -K - -fsS -o /dev/null -m 15 --retry 2 --retry-delay 3
SH
chmod 755 "$PING"

mkdir -p "${DROPIN%/*}"
printf '[Service]\n# "-": a ping that does not go out must not mark the cleanup as failed.\nExecStartPost=-%s\n' "$PING" > "$DROPIN"
chmod 755 "${DROPIN%/*}"; chmod 644 "$DROPIN"
systemctl daemon-reload

"$PING" || { echo "The good ping did not go out. Check the URL and run this again." >&2; exit 1; }
echo "Good ping sent."

# Real alert path: pretend the limit is 1%, dry run, and keep the test out of the log file.
echo "Sending the test alert (dry run, nothing is cleaned)..."
rc=0
CLEAN_PCT=1 WARN_PCT=1 LOG_FILE=/dev/null "$WATCH" --auto --dry-run >/dev/null 2>&1 || rc=$?
[[ $rc -eq 2 ]] || { echo "Unexpected result of the test: $rc" >&2; exit 1; }
read -rp "Test alert sent. Wait for the email, then press Enter to close the alert. " _ || true

systemctl start disk-watch.service
echo "Done. Last line of the log:"
tail -n 1 /var/log/disk-watch.log
