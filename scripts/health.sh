#!/usr/bin/env bash
# Quick health probe of all smart-home services. Exit 0 if everything responds, non-zero otherwise.
set -uo pipefail

LAB="${LAB:-dmitry@lab}"
HOST="${HOST:-lab}"

failed=0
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
check portainer    "https://$HOST:9443" 200

echo "==> MQTT broker (1883)"
if command -v nc >/dev/null && nc -z -w 3 "$HOST" 1883; then
  echo "  mqtt5           tcp://$HOST:1883 OK"
else
  echo "  mqtt5           tcp://$HOST:1883 FAIL"
  failed=$((failed+1))
fi

echo "==> Container states"
ssh "$LAB" "docker ps --format 'table {{.Names}}\t{{.Status}}'"

echo "==> z2m last error (if any)"
ssh "$LAB" "tail -3 /opt/zb2mqtt/data/log/log.log 2>/dev/null | grep -E 'error|warn' || echo '(no recent errors)'"

[[ $failed -eq 0 ]] && echo "==> ALL OK" || { echo "==> $failed FAILURE(S)"; exit 1; }
