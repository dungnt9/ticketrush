#!/usr/bin/env bash
# Zero-downtime test: send continuous traffic through the Ingress while
# restarting booking-api. Passes only if NO request fails during the rollout.
# Usage: ./scripts/k8s-zero-downtime-test.sh [base_url] [namespace]
set -uo pipefail
BASE="${1:-http://ticketrush.localtest.me:8090}"
NS="${2:-ticketrush}"
LOG=$(mktemp)

# 4 parallel clients hammering a DB-backed endpoint
for c in 1 2 3 4; do
  ( while [ ! -f "$LOG.stop" ]; do
      curl -s -o /dev/null -w "%{http_code}\n" --max-time 5 "$BASE/api/events" >> "$LOG"
    done ) &
done

sleep 3
echo "rollout restart booking-api ..."
kubectl -n "$NS" rollout restart deploy/booking-api >/dev/null
kubectl -n "$NS" rollout status deploy/booking-api --timeout=180s
sleep 5
touch "$LOG.stop"; wait

TOTAL=$(wc -l < "$LOG")
FAILED=$(grep -vc '^200$' "$LOG" || true)
echo "requests=$TOTAL failed=$FAILED"
grep -v '^200$' "$LOG" | sort | uniq -c
rm -f "$LOG" "$LOG.stop"
[ "$TOTAL" -gt 0 ] && [ "$FAILED" -eq 0 ] && echo PASS || { echo FAIL; exit 1; }
