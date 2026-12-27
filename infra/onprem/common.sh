#!/usr/bin/env bash
# Run on EVERY node (master + workers) as root. Ubuntu Server 24.04.
# Prepares the OS, installs containerd + kubeadm/kubelet/kubectl.
# Mirrors notebook "K8s elroy - Bai 5" and "Devops 4 Bzn - Bai 11", written as an idempotent script.
set -euo pipefail
K8S_MINOR="${K8S_MINOR:-v1.38}"     # check https://kubernetes.io/releases/ for the current minor

echo "==> 1. Swap off (kubelet refuses to run with swap by default)"
swapoff -a
sed -i '/\sswap\s/ s/^#*/#/' /etc/fstab

echo "==> 2. Kernel modules + sysctl for pod networking"
cat > /etc/modules-load.d/k8s.conf <<EOF
overlay
br_netfilter
EOF
modprobe overlay
modprobe br_netfilter
cat > /etc/sysctl.d/k8s.conf <<EOF
net.bridge.bridge-nf-call-iptables  = 1
net.bridge.bridge-nf-call-ip6tables = 1
net.ipv4.ip_forward                 = 1
EOF
sysctl --system >/dev/null

echo "==> 3. containerd (systemd cgroup driver, must match kubelet)"
apt-get update -qq
apt-get install -y -qq containerd apt-transport-https ca-certificates curl gpg
mkdir -p /etc/containerd
containerd config default > /etc/containerd/config.toml
sed -i 's/SystemdCgroup = false/SystemdCgroup = true/' /etc/containerd/config.toml
systemctl restart containerd
systemctl enable containerd

echo "==> 4. kubeadm, kubelet, kubectl ${K8S_MINOR} (pinned: no surprise upgrades)"
mkdir -p /etc/apt/keyrings
curl -fsSL "https://pkgs.k8s.io/core:/stable:/${K8S_MINOR}/deb/Release.key" \
  | gpg --dearmor --yes -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg
echo "deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/${K8S_MINOR}/deb/ /" \
  > /etc/apt/sources.list.d/kubernetes.list
apt-get update -qq
apt-get install -y -qq kubelet kubeadm kubectl cri-tools   # cri-tools = crictl, to debug containers
apt-mark hold kubelet kubeadm kubectl
systemctl enable kubelet

echo "==> done on $(hostname)"
