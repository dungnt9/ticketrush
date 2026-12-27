#!/usr/bin/env bash
# Build the kubeadm cluster on the VMware lab VMs from the host (Git Bash or WSL).
# Prerequisite: infra/onprem/vmware/New-LabVms.ps1 has created the VMs and cloud-init finished.
#
#   bash infra/onprem/bootstrap-cluster.sh
#
# Steps: copy common.sh to every node and run it, run master.sh on the master,
# join the workers with a fresh token, copy the kubeconfig to ./kubeconfig-onprem (git-ignored).
# Safe to run again: finished steps are skipped.
set -euo pipefail

# VMnet8 subnet: read from the VMware NAT config, or set NAT_PREFIX yourself.
NAT_CONF=/c/ProgramData/VMware/vmnetnat.conf
if [ -z "${NAT_PREFIX:-}" ] && [ -f "$NAT_CONF" ]; then
  NAT_PREFIX="$(sed -nE 's/^[[:space:]]*ip[[:space:]]*=[[:space:]]*([0-9]+\.[0-9]+\.[0-9]+)\..*/\1/p' "$NAT_CONF" | head -1)"
fi
NAT_PREFIX="${NAT_PREFIX:?set NAT_PREFIX to the vmnet8 subnet, e.g. 192.168.77}"
SSH_KEY="${SSH_KEY:-$HOME/.ssh/ticketrush_lab_ed25519}"
ADMIN_USER="${ADMIN_USER:-ops}"
MASTER_IP="${NAT_PREFIX}.41"                       # must match vmware/lab.psd1
WORKER_IPS=("${NAT_PREFIX}.42" "${NAT_PREFIX}.43")
HERE="$(cd "$(dirname "$0")" && pwd)"
KUBECONFIG_OUT="${KUBECONFIG_OUT:-$HERE/../../kubeconfig-onprem}"

SSH_OPTS=(-i "$SSH_KEY" -o StrictHostKeyChecking=accept-new -o ConnectTimeout=10)

remote() {   # remote <ip> <command...>
  local ip="$1"; shift
  ssh "${SSH_OPTS[@]}" "${ADMIN_USER}@${ip}" "$@"
}

prepare_node() {
  local ip="$1"
  echo "==> [$ip] common.sh"
  scp "${SSH_OPTS[@]}" "$HERE/common.sh" "${ADMIN_USER}@${ip}:/tmp/common.sh"
  remote "$ip" "sudo bash /tmp/common.sh"
}

echo "==> 0. SSH reachability"
for ip in "$MASTER_IP" "${WORKER_IPS[@]}"; do
  remote "$ip" true || { echo "cannot ssh to $ip"; exit 1; }
done

echo "==> 1. Prepare every node"
# In parallel: mostly downloads. Wait for each PID, so one failed node stops the script.
pids=()
for ip in "$MASTER_IP" "${WORKER_IPS[@]}"; do
  prepare_node "$ip" 2>&1 | sed "s/^/[$ip] /" &
  pids+=("$!")
done
for pid in "${pids[@]}"; do wait "$pid"; done

echo "==> 2. Control plane"
# Always run it: master.sh skips kubeadm init when done, but still finishes a half-installed Calico.
scp "${SSH_OPTS[@]}" "$HERE/master.sh" "${ADMIN_USER}@${MASTER_IP}:/tmp/master.sh"
remote "$MASTER_IP" "sudo MASTER_IP=$MASTER_IP bash /tmp/master.sh"

echo "==> 3. Join workers"
JOIN_CMD="$(remote "$MASTER_IP" "sudo kubeadm token create --print-join-command")"
for ip in "${WORKER_IPS[@]}"; do
  if remote "$ip" "test -f /etc/kubernetes/kubelet.conf"; then
    echo "    [$ip] already joined"
  else
    echo "    [$ip] joining"
    remote "$ip" "sudo $JOIN_CMD"
  fi
done

echo "==> 4. kubeconfig -> $KUBECONFIG_OUT"
remote "$MASTER_IP" "sudo cat /etc/kubernetes/admin.conf" > "$KUBECONFIG_OUT"
chmod 600 "$KUBECONFIG_OUT"

echo "==> 5. Wait for nodes (each one downloads the Calico images: over 10 minutes on a slow link)"
KUBECONFIG="$KUBECONFIG_OUT" kubectl wait --for=condition=Ready node --all --timeout=1500s
KUBECONFIG="$KUBECONFIG_OUT" kubectl get nodes -o wide
