#!/usr/bin/env bash
# Install backup tooling into the kind cluster: SeaweedFS (S3) + Velero + nightly schedule.
# Idempotent: safe to re-run. Credentials are generated here and live only in cluster Secrets.
set -euo pipefail
cd "$(dirname "$0")/.."
VELERO_CHART_VERSION=12.2.6

echo "[1/5] S3 credentials (generated once, reused on re-run)"
kubectl create namespace backup-storage --dry-run=client -o yaml | kubectl apply -f -
kubectl create namespace velero --dry-run=client -o yaml | kubectl apply -f -
if ! kubectl -n velero get secret velero-s3 >/dev/null 2>&1; then
  KEY=$(openssl rand -hex 10); SECRET=$(openssl rand -hex 20)
  kubectl -n velero create secret generic velero-s3 \
    --from-literal=cloud="$(printf '[default]\naws_access_key_id=%s\naws_secret_access_key=%s\n' "$KEY" "$SECRET")"
  kubectl -n backup-storage create secret generic seaweedfs-s3 \
    --from-literal=s3.json="{\"identities\":[{\"name\":\"velero\",\"credentials\":[{\"accessKey\":\"$KEY\",\"secretKey\":\"$SECRET\"}],\"actions\":[\"Admin\",\"Read\",\"Write\",\"List\",\"Tagging\"]}]}"
fi

echo "[2/5] SeaweedFS"
kubectl apply -f deploy/backup/seaweedfs.yaml
kubectl -n backup-storage rollout status deploy/seaweedfs --timeout=180s

echo "[3/5] bucket 'velero'"
for i in $(seq 1 20); do
  if echo "s3.bucket.create -name velero" | kubectl -n backup-storage exec -i deploy/seaweedfs -- weed shell >/dev/null 2>&1; then break; fi
  sleep 3
done

echo "[4/5] Velero"
helm repo add vmware-tanzu https://vmware-tanzu.github.io/helm-charts >/dev/null 2>&1 || true
helm upgrade --install velero vmware-tanzu/velero --version "$VELERO_CHART_VERSION" -n velero \
  -f deploy/backup/velero-values.yaml --wait --timeout 10m

echo "[5/5] nightly schedule"
kubectl apply -f deploy/backup/schedule-ticketrush.yaml
kubectl -n velero get backupstoragelocation
