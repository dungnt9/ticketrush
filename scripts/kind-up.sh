#!/usr/bin/env bash
# Reproducible local Kubernetes lab: kind cluster + ingress-nginx + TicketRush (Helm).
# Requirements: docker, kind, kubectl, helm, openssl.   Teardown: kind delete cluster --name ticketrush
set -euo pipefail
cd "$(dirname "$0")/.."
CLUSTER=ticketrush
NS=ticketrush

step() { echo; echo "==> $*"; }

step "1. Cluster (1 control-plane + 2 workers)"
if ! kind get clusters | grep -qx "$CLUSTER"; then
  kind create cluster --config infra/kind/cluster.yaml
fi
kubectl wait --for=condition=Ready node --all --timeout=180s

step "2. ingress-nginx"
kubectl apply -f https://kind.sigs.k8s.io/examples/ingress/deploy-ingress-nginx.yaml
# The kind manifest does not pin the controller to the node that has the host port
# mapping (8090->80). Pin it to the control-plane (label ingress-ready=true).
kubectl -n ingress-nginx patch deploy ingress-nginx-controller --type=strategic -p \
  '{"spec":{"template":{"spec":{"nodeSelector":{"ingress-ready":"true","kubernetes.io/os":"linux"},
    "tolerations":[{"key":"node-role.kubernetes.io/control-plane","operator":"Exists","effect":"NoSchedule"}]}}}}'
kubectl -n ingress-nginx rollout status deploy/ingress-nginx-controller --timeout=300s

step "3. metrics-server (CPU/memory metrics for kubectl top and HPA)"
helm repo add metrics-server https://kubernetes-sigs.github.io/metrics-server/ >/dev/null
helm repo update metrics-server >/dev/null
# kind kubelets use self-signed serving certificates, so TLS verification is skipped (lab only).
helm upgrade --install metrics-server metrics-server/metrics-server -n kube-system \
  --set 'args={--kubelet-insecure-tls}' --wait --timeout 5m

step "4. Local registry, reachable from the cluster nodes as localhost:5001"
docker compose -f infra/registry/docker-compose.yml up -d
docker network connect kind ticketrush-registry 2>/dev/null || true    # already connected: fine
# https://kind.sigs.k8s.io/docs/user/local-registry/ : inside a node "localhost" is the node itself,
# so containerd is told to fetch localhost:5001 from the registry container.
for node in $(kind get nodes --name "$CLUSTER"); do
  echo '[host."http://ticketrush-registry:5000"]' | docker exec -i "$node" sh -c \
    'mkdir -p /etc/containerd/certs.d/localhost:5001 && cat > /etc/containerd/certs.d/localhost:5001/hosts.toml'
done
until curl -fsS http://localhost:5001/v2/ >/dev/null 2>&1; do sleep 1; done
# First start on a new machine: Jenkins has not pushed anything yet, so build the released tag here.
VALUES=deploy/helm/ticketrush/values-kind.yaml
TAG="$(grep -m1 'tag:' "$VALUES" | awk '{print $2}')"
for app in booking-api frontend; do
  IMAGE="localhost:5001/ticketrush/$app:$TAG"
  docker manifest inspect --insecure "$IMAGE" >/dev/null 2>&1 && continue
  docker build -t "$IMAGE" "app/$app"
  docker push "$IMAGE"
done

step "5. Namespace + DB secret (generated, never stored in Git)"
kubectl create namespace "$NS" --dry-run=client -o yaml | kubectl apply -f -
if ! kubectl -n "$NS" get secret ticketrush-db >/dev/null 2>&1; then
  kubectl -n "$NS" create secret generic ticketrush-db \
    --from-literal=POSTGRES_PASSWORD="$(openssl rand -hex 16)"
fi

step "6. Helm install/upgrade (with values-kind.yaml)"
if kubectl -n argocd get application ticketrush-kind >/dev/null 2>&1; then
  echo "    Argo CD manages the release, skipping Helm"
else
  # ServiceMonitor/PrometheusRule exist only after the monitoring stack is installed (lesson M5).
  MONITORING=false
  kubectl get crd servicemonitors.monitoring.coreos.com >/dev/null 2>&1 && MONITORING=true
  helm upgrade --install ticketrush deploy/helm/ticketrush -n "$NS" \
    -f "$VALUES" --set monitoring.enabled="$MONITORING" --wait --timeout 5m
fi
kubectl -n "$NS" get pods -o wide

step "Done: http://ticketrush.localtest.me:8090"
echo "Tests: bash scripts/smoke-test.sh http://ticketrush.localtest.me:8090"
echo "       bash scripts/k8s-zero-downtime-test.sh"
