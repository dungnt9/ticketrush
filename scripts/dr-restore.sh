#!/usr/bin/env bash
# Disaster recovery for the ticketrush namespace from a Velero backup (runbook: docs/runbooks/restore-database.md).
#   ./scripts/dr-restore.sh <backup-name>        e.g. ticketrush-daily-20261226190000
# Steps: pause Argo CD auto-sync -> Velero restore -> pg_restore the dump -> smoke test -> resume Argo CD.
set -euo pipefail
cd "$(dirname "$0")/.."
BACKUP=${1:?usage: $0 <backup-name>   (list: kubectl -n velero get backups)}
RESTORE="restore-$(date +%Y%m%d%H%M%S)"
APP=ticketrush-kind
export MSYS_NO_PATHCONV=1   # Git Bash: do not rewrite /backup into a Windows path
T0=$(date +%s)

echo "[1/5] pause Argo CD auto-sync (otherwise it recreates an EMPTY database while we restore)"
kubectl -n argocd patch application "$APP" --type json \
  -p '[{"op":"remove","path":"/spec/syncPolicy/automated"}]' 2>/dev/null || true

echo "[2/5] Velero restore $RESTORE from $BACKUP"
kubectl apply -f - <<YAML
apiVersion: velero.io/v1
kind: Restore
metadata:
  name: $RESTORE
  namespace: velero
spec:
  backupName: $BACKUP
  includedNamespaces: [ticketrush]
YAML
for _ in $(seq 1 120); do
  PHASE=$(kubectl -n velero get restore "$RESTORE" -o jsonpath='{.status.phase}')
  case "$PHASE" in Completed) break ;; Failed|PartiallyFailed) echo "restore $PHASE"; exit 1 ;; esac
  sleep 5
done
echo "      restore $PHASE after $(( $(date +%s) - T0 ))s"

echo "[3/5] wait for postgres, then load the logical dump"
kubectl -n ticketrush wait --for=condition=Ready pod/postgres-0 --timeout=300s
kubectl -n ticketrush exec postgres-0 -c postgres -- \
  pg_restore -U ticketrush -d ticketrush --clean --if-exists /backup/ticketrush.dump

echo "[4/5] app pods + smoke test"
kubectl -n ticketrush rollout status deploy/booking-api --timeout=300s
kubectl -n ticketrush rollout status deploy/frontend --timeout=300s
echo "      RTO (namespace restored and serving): $(( $(date +%s) - T0 ))s"

echo "[5/5] resume Argo CD auto-sync"
kubectl -n argocd patch application "$APP" --type merge \
  -p '{"spec":{"syncPolicy":{"automated":{"prune":true,"selfHeal":true}}}}'
