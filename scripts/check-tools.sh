#!/usr/bin/env bash
# Is this machine ready? Prints every tool, its version, or how to install it, then RAM, CPU,
# disk and ports. WARN lines do not block. Changes nothing.
set -uo pipefail
missing=0
check() {   # check <required|optional> <name> <install hint> <version command...>
  local need="$1" name="$2" hint="$3" out; shift 3
  if out="$("$@" 2>/dev/null)" && [ -n "$out" ]; then
    printf 'ok       %-10s %s\n' "$name" "$(echo "$out" | head -1)"
  else
    printf '%-8s %-10s -> %s\n' "$([ "$need" = required ] && echo MISSING || echo optional)" "$name" "$hint"
    [ "$need" = required ] && missing=1
  fi
}
check required git     "winget install -e --id Git.Git"              git --version
check required docker  "winget install -e --id Docker.DockerDesktop" docker --version
check required engine  "start Docker Desktop and wait until it says Running" docker info --format '{{.ServerVersion}}'
check required kubectl "winget install -e --id Kubernetes.kubectl"   kubectl version --client
check required kind    "winget install -e --id Kubernetes.kind"      kind version
check required helm    "winget install -e --id Helm.Helm"            helm version --short
check required openssl "comes with Git for Windows: use Git Bash"    openssl version
check optional k6        "lesson M4: winget install -e --id GrafanaLabs.k6"      k6 version
check optional terraform "lesson M6: winget install -e --id Hashicorp.Terraform" terraform version
check optional aws       "lesson M6: winget install -e --id Amazon.AWSCLI"       aws --version
check optional vmrun     "lesson M9: docs/setup/04-vmware-lab.md" ls "/c/Program Files/VMware/VMware Workstation/vmrun.exe"

atleast() {   # atleast <name> <value> <wanted> <unit> <hint>
  if [ -z "$2" ]; then printf 'WARN     %-10s could not be read\n' "$1"
  elif [ "$2" -ge "$3" ]; then printf 'ok       %-10s %s %s\n' "$1" "$2" "$4"
  else printf 'WARN     %-10s %s %s, recommended %s -> %s\n' "$1" "$2" "$4" "$3" "$5"; fi
}
echo
if command -v powershell.exe >/dev/null; then
  read -r ram cpu disk <<< "$(powershell.exe -NoProfile -Command '$c = Get-CimInstance Win32_ComputerSystem
    "{0} {1} {2}" -f [math]::Round($c.TotalPhysicalMemory/1GB), $c.NumberOfLogicalProcessors, [math]::Floor((Get-PSDrive C).Free/1GB)' 2>/dev/null </dev/null | tr -d '\r')"
  atleast ram     "${ram:-}"  16 GB      "8 GB is enough for Docker Compose only"
  atleast cpu     "${cpu:-}"  4  threads "the cluster will be slow"
  atleast "disk C:" "${disk:-}" 60 "GB free" "free some space before building the whole lab"
fi
for p in 8088:Compose 8090:kind 5001:registry 8081:Jenkins; do (
  # A busy port is normal when that part of TicketRush is already running.
  if (exec 3<>"/dev/tcp/127.0.0.1/${p%%:*}") 2>/dev/null; then
    printf 'WARN     port %-5s in use -> fine if TicketRush (%s) is running, otherwise see docs/setup/troubleshooting.md\n' "${p%%:*}" "${p#*:}"
  else printf 'ok       port %-5s free (%s)\n' "${p%%:*}" "${p#*:}"; fi ) &
done
wait
[ -n "$(git config user.name)" ] && [ -n "$(git config user.email)" ] && echo "ok       git identity set" \
  || echo "optional git identity -> only for releases: docs/setup/03-kubernetes-kind.md, section 3"
echo
[ "$missing" -eq 0 ] && echo "READY" || { echo "Install the MISSING tools, open a NEW terminal, run this again."; exit 1; }
