#!/usr/bin/env bash
# Deploy TicketRush on the kubeadm lab cluster, from the host (Git Bash).
# Prerequisite: bootstrap-cluster.sh has finished. Needs docker (images), kubectl, helm, openssl.
#   bash infra/onprem/deploy-app.sh
set -euo pipefail

# VMnet8 subnet: read from the VMware NAT config, or set NAT_PREFIX yourself.
NAT_CONF=/c/ProgramData/VMware/vmnetnat.conf
if [ -z "${NAT_PREFIX:-}" ] && [ -f "$NAT_CONF" ]; then
  NAT_PREFIX="$(sed -nE 's/^[[:space:]]*ip[[:space:]]*=[[:space:]]*([0-9]+\.[0-9]+\.[0-9]+)\..*/\1/p' "$NAT_CONF" | head -1)"
fi
NAT_PREFIX="${NAT_PREFIX:?set NAT_PREFIX to the vmnet8 subnet, e.g. 192.168.77}"
SSH_KEY="${SSH_KEY:-$HOME/.ssh/ticketrush_lab_ed25519}"
ADMIN_USER="${ADMIN_USER:-ops}"
WORKER_IPS=("${NAT_PREFIX}.42" "${NAT_PREFIX}.43")
LOCAL_PATH_VERSION="${LOCAL_PATH_VERSION:-v0.0.39}"
HTTP_NODEPORT=30080
NS=ticketrush
cd "$(dirname "$0")/../.."
export KUBECONFIG="$PWD/kubeconfig-onprem"      # never touches the kind context in ~/.kube/config
VALUES=deploy/helm/ticketrush/values-onprem.yaml
TAG="$(grep -m1 'tag:' "$VALUES" | awk '{print $2}')"
IMAGES=("ticketrush/booking-api:$TAG" "ticketrush/frontend:$TAG" postgres:16-alpine)
HOST="ticketrush.${NAT_PREFIX//./-}-42.sslip.io"   # sslip.io resolves it to k8s-worker1: no hosts-file edit
SSH_OPTS=(-i "$SSH_KEY" -o StrictHostKeyChecking=accept-new -o ConnectTimeout=10)

echo "==> 1. StorageClass: local-path-provisioner $LOCAL_PATH_VERSION (default)"
kubectl apply -f "https://raw.githubusercontent.com/rancher/local-path-provisioner/${LOCAL_PATH_VERSION}/deploy/local-path-storage.yaml"
kubectl patch storageclass local-path -p '{"metadata":{"annotations":{"storageclass.kubernetes.io/is-default-class":"true"}}}'

echo "==> 2. Images -> containerd on the workers: ${IMAGES[*]}"
for app in booking-api frontend; do
  docker image inspect "ticketrush/$app:$TAG" >/dev/null 2>&1 || docker build -t "ticketrush/$app:$TAG" "app/$app"
done
docker image inspect postgres:16-alpine >/dev/null 2>&1 || docker pull postgres:16-alpine
pids=()
for ip in "${WORKER_IPS[@]}"; do
  docker save "${IMAGES[@]}" | ssh "${SSH_OPTS[@]}" "${ADMIN_USER}@${ip}" "sudo ctr -n k8s.io images import -" &
  pids+=("$!")
done
for pid in "${pids[@]}"; do wait "$pid"; done

echo "==> 3. ingress-nginx on NodePort $HTTP_NODEPORT"
helm upgrade --install ingress-nginx ingress-nginx --repo https://kubernetes.github.io/ingress-nginx \
  -n ingress-nginx --create-namespace \
  --set controller.service.type=NodePort --set controller.service.nodePorts.http="$HTTP_NODEPORT" \
  --wait --timeout 8m

echo "==> 4. Namespace + DB secret (generated, never stored in Git)"
kubectl create namespace "$NS" --dry-run=client -o yaml | kubectl apply -f -
if ! kubectl -n "$NS" get secret ticketrush-db >/dev/null 2>&1; then
  kubectl -n "$NS" create secret generic ticketrush-db --from-literal=POSTGRES_PASSWORD="$(openssl rand -hex 16)"
fi

echo "==> 5. TicketRush"
helm upgrade --install ticketrush deploy/helm/ticketrush -n "$NS" -f "$VALUES" --set ingress.host="$HOST" --wait --timeout 5m
kubectl -n "$NS" get pods -o wide

echo "Test: bash scripts/smoke-test.sh http://$HOST:$HTTP_NODEPORT"
