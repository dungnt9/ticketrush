# VMware Workstation lab automation

Status: used on 2026-12-27 to create the 3 VMs of the lab. Lesson, results and incidents: `docs/learn/M9-kubeadm-onprem.md`.

| File | Role |
|---|---|
| `Install-Workstation.ps1` | verify (MD5 + Broadcom Authenticode signature) and silently install Workstation 26H2 |
| `lab.psd1` | the lab definition: VM folder (D:), nodes, CPU/RAM, IP last octet |
| `VmwareLab.psm1` | helpers: find vmrun/ovftool, read the NAT subnet, build the cloud-init seed ISO (IMAPI2, built into Windows), edit `.vmx` |
| `New-LabVms.ps1` | import the Ubuntu 24.04 cloud image (OVA) per node, grow disk, set hardware, attach seed ISO, start headless, wait for SSH |
| `Stop-LabVms.ps1` | shut the VMs down cleanly; `New-LabVms.ps1` starts them again |
| `cloud-init/*.yaml` | user `ops` with SSH key only, static IP on the VMware NAT network, `/etc/hosts` |

Why a cloud image + cloud-init and not the ISO installer: no clicking through the installer, each VM is reproducible from code in minutes, and the download is ~600 MB instead of 3 GB.

Order:
1. `Install-Workstation.ps1` (skip if VMware is installed). If it asks for a restart, restart and run it again.
2. `lab.psd1`: change `VmRoot` if there is no D: drive. `New-LabVms.ps1` downloads and verifies the Ubuntu image.
3. Free about 6 GB of RAM: stop the ClinicUp lab and the kind cluster.
4. `New-LabVms.ps1`
5. `bash infra/onprem/bootstrap-cluster.sh` (kubeadm, Calico, join workers)
6. `bash infra/onprem/deploy-app.sh` (storage, ingress, TicketRush)
