#!/usr/bin/env bash
# Quick smoke test of all smart-home services. Hits each HTTP endpoint
# from the workstation, plus a TCP probe of the MQTT broker, and prints
# container status from lab. Exits 0 when everything responds, non-zero
# (with a count) on any failure — usable in scripts and CI.
#
# Note: deliberately uses `set -uo pipefail` (no -e) so individual probe
# failures don't abort the whole run; we want the full picture every time.
set -uo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
if [ -f "$REPO_DIR/.env" ]; then
  set -a; . "$REPO_DIR/.env"; set +a
fi

LAB="${LAB:-$USER@lab}"
HOST="${HOST:-${LAB##*@}}"

failed=0

# Probe one HTTP endpoint. We accept either the explicit expected code or
# any 2xx/3xx — z2m's frontend, for example, returns 401 without a token
# but 302 to the login page from /, both of which are "alive" signals.
# Using `|| echo 000` ensures `code` is set even when curl itself fails
# (DNS, connection refused, timeout) — which becomes our FAIL marker.
check() {
  local name="$1" url="$2" expect="${3:-200}"
  local code
  code="$(curl -ks -o /dev/null -w '%{http_code}' --max-time 5 "$url" || echo 000)"
  if [[ "$code" == "$expect" || "$code" =~ ^[23] ]]; then
    printf "  %-15s %s -> %s OK\n" "$name" "$url" "$code"
  else
    printf "  %-15s %s -> %s FAIL\n" "$name" "$url" "$code"
    failed=$((failed+1))
  fi
}

echo "==> HTTP endpoints"
check homeassistant "http://$HOST:8123" 200
check zb2mqtt      "http://$HOST:8080" 200
check nodered      "http://$HOST:1880" 200
# Portainer listens on the box's loopback only, so probe it from the box.
code="$(ssh -o BatchMode=yes -o ConnectTimeout=5 "$LAB" "curl -ks -o /dev/null -w '%{http_code}' --max-time 5 https://127.0.0.1:9443" 2>/dev/null || echo 000)"
if [[ "$code" =~ ^[23] ]]; then
  printf "  %-15s %s -> %s OK\n" portainer "https://127.0.0.1:9443 (on $LAB)" "$code"
else
  printf "  %-15s %s -> %s FAIL\n" portainer "https://127.0.0.1:9443 (on $LAB)" "$code"
  failed=$((failed+1))
fi

echo "==> MQTT broker (1883)"
# Prefer netcat; fall back to bash's built-in /dev/tcp redirection so the
# probe still works on workstations without nc installed.
if command -v nc >/dev/null; then
  nc -z -w 3 "$HOST" 1883 && mqtt_ok=1 || mqtt_ok=0
else
  (timeout 3 bash -c "exec 3<>/dev/tcp/$HOST/1883" 2>/dev/null) && mqtt_ok=1 || mqtt_ok=0
fi
if [ "$mqtt_ok" = 1 ]; then
  echo "  mqtt5           tcp://$HOST:1883 OK"
else
  echo "  mqtt5           tcp://$HOST:1883 FAIL"
  failed=$((failed+1))
fi

echo "==> Container states"
ssh "$LAB" "docker ps --format 'table {{.Names}}\t{{.Status}}'"

echo "==> z2m recent errors/warnings (if any)"
# z2m logs to journald (via the journald log driver in compose.yaml). The
# on-disk log dir uses time-stamped subdirectories — journalctl is easier.
ssh "$LAB" "journalctl CONTAINER_NAME=zb2mqtt -n 100 --no-pager 2>/dev/null \
  | grep -iE 'error|warn' | tail -3 || echo '(no recent errors)'"

[[ $failed -eq 0 ]] && echo "==> ALL OK" || { echo "==> $failed FAILURE(S)"; exit 1; }
