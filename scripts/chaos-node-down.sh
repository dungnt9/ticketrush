#!/usr/bin/env bash
# Chaos test: stop a kind node (its Docker container) under steady traffic and record availability.
#   ./scripts/chaos-node-down.sh ticketrush-worker2 [seconds_down]
# Output: one line per 5s window with OK / failed request counts, then the node comes back.
set -euo pipefail
NODE=${1:?usage: $0 <kind-node-container> [seconds_down]}
DOWN=${2:-120}
URL=${URL:-http://ticketrush.localtest.me:8090/api/events}

window() {   # ~10 requests/s for 5s; print "ok failed"
  local ok=0 bad=0 code
  for _ in $(seq 1 50); do
    code=$(curl -s -o /dev/null -m 2 -w '%{http_code}' "$URL" || true)
    if [ "$code" = 200 ]; then ok=$((ok+1)); else bad=$((bad+1)); fi
    sleep 0.1
  done
  echo "$ok $bad"
}

T0=$(date +%s)
echo "t(s) ok failed event"
echo "$(( $(date +%s)-T0 )) $(window) baseline"
docker stop "$NODE" >/dev/null; echo "$(( $(date +%s)-T0 )) - - node $NODE stopped"
END=$(( $(date +%s) + DOWN ))
while [ "$(date +%s)" -lt "$END" ]; do echo "$(( $(date +%s)-T0 )) $(window)"; done
docker start "$NODE" >/dev/null; echo "$(( $(date +%s)-T0 )) - - node $NODE started"
for _ in $(seq 1 6); do echo "$(( $(date +%s)-T0 )) $(window)"; done
