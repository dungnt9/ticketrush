#!/usr/bin/env bash
# Is this machine ready? Prints every tool, its version, or how to install it. Changes nothing.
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
[ "$missing" -eq 0 ] && echo "READY" || { echo "Install the MISSING tools, open a NEW terminal, run this again."; exit 1; }
