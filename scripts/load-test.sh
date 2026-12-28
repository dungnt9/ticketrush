#!/usr/bin/env bash
# Flash-sale load test on the kind cluster: add stock -> k6 -> compare k6's count with the database -> clean up.
#   ./scripts/load-test.sh [name]     results go to loadtest/results/<name>-k6.txt and <name>-k6-summary.json
#   PEAK_RPS=50 ./scripts/load-test.sh smoke
set -euo pipefail
cd "$(dirname "$0")/.."
NAME="${1:-run-$(date +%Y%m%d-%H%M)}"
OUT="loadtest/results/$NAME"
K6="$(command -v k6 || echo "/c/Program Files/k6/k6.exe")"
db() { kubectl -n ticketrush exec -i postgres-0 -c postgres -- psql -v ON_ERROR_STOP=1 -qtA -U ticketrush -d ticketrush "$@"; }

db < loadtest/seed.sql
trap 'db < loadtest/cleanup.sql' EXIT

STATUS=0
"$K6" run --quiet -e PEAK_RPS="${PEAK_RPS:-100}" --summary-export "$OUT-k6-summary.json" loadtest/flash-sale.js > "$OUT-k6.txt" 2>&1 || STATUS=$?
grep -E 'reserve_(sold|sold_out)_ms|name:events|http_req_failed|http_reqs|seats_|dropped' "$OUT-k6.txt" || true

# Every 200 answer must be exactly one row in the database: more answers than rows = a seat sold twice.
SOLD_API="$(node -p "require('./$OUT-k6-summary.json').metrics.seats_sold?.count ?? 0")"
SOLD_DB="$(db -c "SELECT count(*) FROM seats s JOIN events e ON e.id = s.event_id WHERE e.name LIKE 'Load test %' AND s.status = 'RESERVED'" | tr -d '\r')"
echo "Seats sold: API said $SOLD_API, database has $SOLD_DB" | tee -a "$OUT-k6.txt"
[ "$SOLD_API" -eq "$SOLD_DB" ] || { echo "FAIL: the counts differ"; exit 1; }
[ "$STATUS" -eq 0 ] && echo PASS || { echo "FAIL: a k6 threshold was crossed"; exit "$STATUS"; }
