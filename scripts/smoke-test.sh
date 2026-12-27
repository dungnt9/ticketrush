#!/usr/bin/env bash
# Smoke + concurrency test.
# Usage: ./scripts/smoke-test.sh [base_url]   (default http://localhost:8088)
# Proves the core business rule: 50 parallel buyers for ONE seat => exactly 1 wins.
set -euo pipefail
BASE="${1:-http://localhost:8088}"
fail() { echo "FAIL: $*"; exit 1; }

echo "1) frontend up";   curl -fsS "$BASE/healthz" >/dev/null || fail "frontend"
echo "2) events API";    curl -fsS "$BASE/api/events" | grep -q "Concert" || fail "events"

SEAT=$(curl -fsS "$BASE/api/events/1/seats" | grep -o '"id":[0-9]*,"label":"[A-J][0-9]*","status":"AVAILABLE"' | head -1 | grep -o '"id":[0-9]*' | cut -d: -f2)
[ -n "$SEAT" ] || fail "no available seat left (reset with: docker compose down -v)"
echo "3) 50 concurrent reservations for seat id=$SEAT"

TMP=$(mktemp -d)
for i in $(seq 1 50); do
  curl -s -o /dev/null -w "%{http_code}\n" -X POST "$BASE/api/seats/$SEAT/reserve" \
       -H 'Content-Type: application/json' -d "{\"customer\":\"buyer$i\"}" > "$TMP/$i" &
done
wait
OK=$(cat "$TMP"/* | grep -c '^200$' || true)
CONFLICT=$(cat "$TMP"/* | grep -c '^409$' || true)
rm -rf "$TMP"
echo "   200 OK=$OK  409 Conflict=$CONFLICT"
[ "$OK" -eq 1 ] && [ "$CONFLICT" -eq 49 ] || fail "double booking or errors!"
echo "PASS"
