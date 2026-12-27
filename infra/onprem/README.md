# On-prem lab: kubeadm cluster on VMware Workstation (1 master + 2 workers)

Same Helm chart as the kind lab — only the cluster underneath changes.
Requires a 16 GB host with about 6 GB free: stop the kind cluster and the ClinicUp lab first.

## 1. VMs
Defined in [vmware/lab.psd1](vmware/lab.psd1), created from code, stored in `D:\VMs\ticketrush-lab`.

| VM | vCPU | RAM | Disk | IP (VMnet8, NAT) |
|---|---|---|---|---|
| k8s-master | 2 | 2.5 GB | 25 GB | 192.168.77.41 |
| k8s-worker1 | 1 | 1.75 GB | 25 GB | 192.168.77.42 |
| k8s-worker2 | 1 | 1.75 GB | 25 GB | 192.168.77.43 |

`.10`-`.32` belong to the ClinicUp lab. Never run both labs at once (RAM).

## 2. Create the VMs
```powershell
powershell -ExecutionPolicy Bypass -File infra\onprem\vmware\New-LabVms.ps1
```
Details: [vmware/README.md](vmware/README.md).

## 3. Install Kubernetes
```bash
bash infra/onprem/bootstrap-cluster.sh   # Git Bash, needs kubectl
```
It runs `common.sh` on every node, `master.sh` on the master, joins the workers and writes
`./kubeconfig-onprem` (git-ignored). Pod CIDR is `10.244.0.0/16`, so it does not overlap VMnet8 or the LAN.

Verify on master:
```bash
kubectl get nodes -o wide        # all Ready after ~1-2 min (Calico starting)
kubectl get pods -A              # calico-system, kube-system all Running
```

## 4. Deploy TicketRush
```bash
bash infra/onprem/deploy-app.sh   # needs docker, kubectl, helm
bash scripts/smoke-test.sh http://ticketrush.192-168-77-42.sslip.io:30080
```
It installs what kubeadm does not include (local-path-provisioner as default StorageClass, ingress-nginx on
NodePort 30080), copies the images from local Docker into the workers (no registry), then installs the Helm
chart with `values-onprem.yaml`.

## Troubleshooting
| Symptom | Check | Usual cause |
|---|---|---|
| `kubeadm init` preflight error: swap | `swapon --show` | swap still on → rerun `common.sh` |
| Nodes `NotReady` | `kubectl -n calico-system get pods`, `journalctl -u kubelet -f` | CNI not installed yet / pod CIDR overlaps LAN |
| `kubelet` restarts in a loop | `journalctl -u kubelet` | cgroup driver mismatch → `SystemdCgroup = true` |
| Worker join fails: token | — | token expired (24h) → `kubeadm token create --print-join-command` |
| Two nodes behave as one | `cat /etc/machine-id` on each | cloned VM kept the same machine-id |
| Postgres pod `Pending` | `kubectl describe pvc` | no default StorageClass on kubeadm |
