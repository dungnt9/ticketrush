#!/usr/bin/env bash
# Send Alertmanager alerts to Telegram. Newcomer guide: docs/setup/05-telegram-alerts.md
#   bash scripts/setup-telegram-alerts.sh
# Asks for the bot token (hidden), finds the chat id, stores the token in a Kubernetes Secret.
# The token is never written to Git, printed, or put on a command line.
# To skip the questions, export TELEGRAM_BOT_TOKEN and TELEGRAM_CHAT_ID.
set -euo pipefail
cd "$(dirname "$0")/.."
NS=monitoring

kubectl -n "$NS" get statefulset -l app=kube-prometheus-stack-alertmanager -o name 2>/dev/null | grep -q . || {
  echo "Monitoring is not installed in this cluster: do docs/setup/03-kubernetes-kind.md section 2 first." >&2; exit 1; }

if [ -z "${TELEGRAM_BOT_TOKEN:-}" ]; then
  read -rsp "Bot token from @BotFather (hidden while you paste): " TELEGRAM_BOT_TOKEN; echo
fi
TELEGRAM_BOT_TOKEN="$(printf %s "$TELEGRAM_BOT_TOKEN" | tr -d '[:space:]')"
[[ "$TELEGRAM_BOT_TOKEN" =~ ^[0-9]+:[A-Za-z0-9_-]+$ ]] || { echo "That is not a bot token (expected 123456:ABC...)." >&2; exit 1; }

# The URL holds the token, so curl reads it from stdin: other programs cannot see it.
# IPv4 only: Telegram over IPv6 dropped connections during tests.
api() {
  local method="$1"; shift
  printf 'url = "https://api.telegram.org/bot%s/%s"\n' "$TELEGRAM_BOT_TOKEN" "$method" | curl -4 -fsS --retry 3 --retry-all-errors --max-time 20 -K - "$@"
}

echo "[1/4] Check the token"
api getMe >/dev/null || { echo "Telegram refused the token, or there is no internet." >&2; exit 1; }

if [ -z "${TELEGRAM_CHAT_ID:-}" ]; then
  # Telegram only shows a chat after you have written to the bot.
  TELEGRAM_CHAT_ID="$(api getUpdates | grep -oE '"chat":\{"id":-?[0-9]+' | tail -1 | grep -oE -- '-?[0-9]+$' || true)"
  [ -n "$TELEGRAM_CHAT_ID" ] || { echo "No message found: open your bot in Telegram, press Start, send it any text, then run this again." >&2; exit 1; }
fi
[[ "$TELEGRAM_CHAT_ID" =~ ^-?[0-9]+$ ]] || { echo "TELEGRAM_CHAT_ID must be a number." >&2; exit 1; }

echo "[2/4] Test message"
api sendMessage --data-urlencode "chat_id=${TELEGRAM_CHAT_ID}" --data-urlencode "text=TicketRush: the bot can reach you" >/dev/null

echo "[3/4] Secret with the bot token (mounted into Alertmanager as a file)"
kubectl apply -f - >/dev/null <<SECRET
apiVersion: v1
kind: Secret
metadata: {name: alertmanager-telegram, namespace: $NS}
stringData: {bot-token: "$TELEGRAM_BOT_TOKEN"}
SECRET

echo "[4/4] Alertmanager config (chat id goes into a temporary file, not the repo)"
TMP=$(mktemp)
trap 'rm -f "$TMP"' EXIT
# Helm --set on a list index would replace the whole receivers list, so substitute in a copy.
sed "s/chat_id: 0 .*/chat_id: ${TELEGRAM_CHAT_ID}/" deploy/monitoring/alertmanager-telegram-values.yaml > "$TMP"
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts >/dev/null
helm upgrade monitoring prometheus-community/kube-prometheus-stack --version 96.10.0 -n "$NS" \
  -f deploy/monitoring/kube-prometheus-stack-values.yaml \
  -f "$TMP" \
  --wait --timeout 10m >/dev/null
echo "Done. See a real alert: docs/setup/05-telegram-alerts.md section 3."
