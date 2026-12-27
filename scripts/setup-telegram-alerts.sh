#!/usr/bin/env bash
# Route Alertmanager alerts to Telegram. Token and chat id never touch Git:
#   TELEGRAM_BOT_TOKEN=123:abc TELEGRAM_CHAT_ID=456 ./scripts/setup-telegram-alerts.sh
# Get the token from @BotFather (/newbot); send any message to the bot, then read the chat id at
#   https://api.telegram.org/bot<TOKEN>/getUpdates   ("chat":{"id":...})
set -euo pipefail
: "${TELEGRAM_BOT_TOKEN:?set TELEGRAM_BOT_TOKEN}"
: "${TELEGRAM_CHAT_ID:?set TELEGRAM_CHAT_ID}"
NS=monitoring

echo "[1/3] Secret with the bot token (mounted into Alertmanager as a file)"
kubectl -n "$NS" create secret generic alertmanager-telegram \
  --from-literal=bot-token="$TELEGRAM_BOT_TOKEN" --dry-run=client -o yaml | kubectl apply -f -

echo "[2/3] Alertmanager config (chat id goes into a temp file, not the repo)"
TMP=$(mktemp)
trap 'rm -f "$TMP"' EXIT
# Helm --set on a list index would replace the whole receivers list, so substitute in a copy.
sed "s/chat_id: 0 .*/chat_id: ${TELEGRAM_CHAT_ID}/" deploy/monitoring/alertmanager-telegram-values.yaml > "$TMP"
helm upgrade monitoring prometheus-community/kube-prometheus-stack --version 96.10.0 -n "$NS" \
  -f deploy/monitoring/kube-prometheus-stack-values.yaml \
  -f "$TMP" \
  --wait --timeout 10m

echo "[3/3] Test message straight from the Bot API"
curl -fsS "https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}/sendMessage" \
  --data-urlencode "chat_id=${TELEGRAM_CHAT_ID}" --data-urlencode "text=TicketRush: Telegram alerts configured" >/dev/null
echo "Done. Stop Postgres to see a real alert (docs/learn/M5-observability.md section 4)."
