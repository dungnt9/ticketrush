#!/usr/bin/env bash
# Run on the MASTER only, as root, after common.sh.
set -euo pipefail
MASTER_IP="${MASTER_IP:?set MASTER_IP, e.g. MASTER_IP=192.168.77.41}"
POD_CIDR="${POD_CIDR:-10.244.0.0/16}"     # must not overlap the VMware NAT (192.168.x.0/24) or your LAN
CALICO_VERSION="${CALICO_VERSION:-v3.33.1}" # check https://github.com/projectcalico/calico/releases

echo "==> kubeadm init"
if [ -f /etc/kubernetes/admin.conf ]; then
  echo "    already initialised, skipping"
else
  kubeadm init --apiserver-advertise-address="$MASTER_IP" --pod-network-cidr="$POD_CIDR"
fi

echo "==> kubeconfig for the admin user"
ADMIN_USER="${SUDO_USER:-root}"
ADMIN_HOME=$(getent passwd "$ADMIN_USER" | cut -d: -f6)
mkdir -p "$ADMIN_HOME/.kube"
cp /etc/kubernetes/admin.conf "$ADMIN_HOME/.kube/config"
chown -R "$ADMIN_USER": "$ADMIN_HOME/.kube"
export KUBECONFIG=/etc/kubernetes/admin.conf

echo "==> Calico CNI (nodes stay NotReady until a CNI is installed)"
CALICO_URL="https://raw.githubusercontent.com/projectcalico/calico/${CALICO_VERSION}/manifests"
# The CRDs are a separate file in this version. Server-side apply: safe to re-run, no annotation size limit.
kubectl apply --server-side -f "$CALICO_URL/operator-crds.yaml"
kubectl wait --for=condition=Established --timeout=60s \
  crd/installations.operator.tigera.io crd/apiservers.operator.tigera.io \
  crd/goldmanes.operator.tigera.io crd/whiskers.operator.tigera.io
kubectl apply --server-side -f "$CALICO_URL/tigera-operator.yaml"
# The default Installation uses 192.168.0.0/16, which would overlap the VMware NAT: rewrite it to POD_CIDR.
# Only once: afterwards the operator owns these fields, and applying them again is a conflict.
if kubectl get installation default >/dev/null 2>&1; then
  echo "    Calico Installation already exists, skipping"
else
  curl -fsSL "$CALICO_URL/custom-resources.yaml" \
    | sed "s|cidr: 192.168.0.0/16|cidr: ${POD_CIDR}|" \
    | kubectl apply --server-side -f -
fi

echo
echo "==> Run this on each worker (token valid 24h; regenerate with: kubeadm token create --print-join-command)"
kubeadm token create --print-join-command
