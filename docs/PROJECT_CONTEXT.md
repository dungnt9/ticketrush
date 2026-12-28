# Project context

Goals, working rules, current state and next steps. Update it in the same commit as any change of state.

_Last updated: 2026-12-27_

## 1. Goal and owner
- **Owner:** Full-stack developer (.NET + React) moving into DevOps/Cloud.
- **Goal:** a production-style portfolio project and a CV for **Middle DevOps / AWS / Kubernetes** roles.
- Everything must be **understood and repeatable by hand**. Every component gets a Vietnamese learning note in `docs/learn/` with these parts:
  - what it is, why it is needed, how it works;
  - how to verify it;
  - troubleshooting;
  - interview points;
  - exercises.
- **Product:** TicketRush, a flash-sale ticket booking app.
  - Stack: .NET 10 API, React (Vite) frontend, PostgreSQL.
  - Platform: Kubernetes + GitOps; AWS later.
  - The core business rule is **no double booking**, enforced with an atomic conditional `UPDATE`.

## 2. Working rules
1. **Commits:** a short subject that says what changed, no trailers.
2. **No fake results.**
   - A step is TESTED only with a real command and its real output, recorded with the date.
   - Untested work is labelled "chưa chạy / not run".
3. **Only the owner** may mark a topic `UNDERSTOOD` in `docs/DEVOPS_LEARNING_PROGRESS.md`. Statuses: `NOT STARTED → ANALYZED → IMPLEMENTED → TESTED → UNDERSTOOD`.
4. **No secrets in Git.**
   - Passwords and tokens are generated at deploy time into Kubernetes Secrets, or read from `.env` / `terraform.tfvars`, which are git-ignored.
5. **Middle-level code structure.**
   - One concern per file, using the community's conventional layout.
   - Do not compress logic into one dense file.
6. **Explain every tool.** Give its version, why it is used, how to install it (Windows 11 commands) and how to verify it. Keep `docs/setup/` up to date.
7. **Pin versions.** Check the real latest tag in the registry before using it. Do not trust memory or blog posts.
8. **Record every real incident:**
   - a one-line entry in the incident log (`docs/DEVOPS_LEARNING_PROGRESS.md`);
   - details in the matching `docs/learn/M*.md`;
   - a post-mortem in `docs/postmortems/` when users would have been affected.
9. **Ask before anything that costs money** (AWS `terraform apply`) or cannot be undone.
10. Language: chat and learning notes in **Vietnamese**; README, code comments and runbooks in **English**.

## 3. Machine and environment
| Item | Value |
|---|---|
| Laptop | Dell, Intel i3 (4 logical CPUs), **16 GB RAM** (8+8 DDR4), Windows 11 Home, ~60 GB free on C: |
| Shells | Git Bash for scripts (`MSYS_NO_PATHCONV=1` when passing `/paths` to `docker`/`kubectl exec`); PowerShell 5.1 |
| Docker Desktop | runs the kind cluster; VM has ~7.6 GB |
| Repo | https://github.com/dungnt9/ticketrush (public), branch `main`; push via Git Credential Manager |
| Port 8080 | **taken** by an unrelated `portfolio` container. Compose uses `FRONTEND_PORT` (default 8088) |

Tools installed with winget are not always on PATH. In Git Bash:
```bash
P=/c/Users/Dung/AppData/Local/Microsoft/WinGet/Packages
export PATH="$PATH:$P/Helm.Helm_Microsoft.Winget.Source_8wekyb3d8bbwe/windows-amd64:$P/Kubernetes.kind_Microsoft.Winget.Source_8wekyb3d8bbwe:$P/Hashicorp.Terraform_Microsoft.Winget.Source_8wekyb3d8bbwe"
# k6: "/c/Program Files/k6/k6.exe"
```
Versions are listed in `docs/setup/`: kind v0.33.0 (K8s v1.37), Helm v4.3.3, Terraform 1.17.3, k6, kubectl.

## 4. Current state of the lab (kind cluster `ticketrush`: 1 control-plane + 2 workers)
| Namespace | What | Installed by |
|---|---|---|
| `ingress-nginx` | ingress-nginx v1.12.1, pinned to the control-plane (hostPort mapping 80→**8090**) | `scripts/kind-up.sh` |
| `kube-system` | metrics-server chart 3.14.0 | `scripts/kind-up.sh` |
| `argocd` | Argo CD v3.6.7; Application `ticketrush-kind` (auto-sync, prune, selfHeal) | `docs/learn/M3-gitops-argocd.md` |
| `ticketrush` | the app (Helm chart `deploy/helm/ticketrush`, values `values.yaml` + `values-kind.yaml`), **deployed by Argo CD from Git** | Argo CD |
| `monitoring` | kube-prometheus-stack 96.10.0, Grafana pinned 12.4.18, Secret `grafana-admin` | `docs/learn/M5-observability.md` §2 |
| (Docker, outside kind) | Jenkins controller + dind: `docker compose -f infra/jenkins/docker-compose.yml up -d` | `infra/jenkins/` |
| `velero`, `backup-storage` | Velero 1.18.2 + SeaweedFS 4.59; Schedule `ticketrush-daily` | `scripts/backup-up.sh` |

- App URL: http://ticketrush.localtest.me:8090
- Grafana: `kubectl -n monitoring port-forward svc/monitoring-grafana 3000:80`

**Release flow (GitOps):**
1. Push the code to `main`. Jenkins tests and scans it, then pushes the images to the local registry (`infra/registry`, `localhost:5001`).
2. Run `./scripts/release-kind.sh`. It takes the newest commit whose images are in the registry, writes the tag into `values-kind.yaml`, commits and pushes. It never builds.
3. Argo CD deploys. To deploy immediately: `kubectl -n argocd annotate application ticketrush-kind argocd.argoproj.io/refresh=hard --overwrite`.
4. **Never `helm upgrade` the app by hand**, because Argo CD owns it.

**Rebuild everything from zero:**
1. `./scripts/kind-up.sh`
2. Argo CD install, then `kubectl apply -f deploy/argocd/ticketrush-kind.yaml`
3. Monitoring install (M5 §2)
4. `./scripts/backup-up.sh`

**Gotcha:** the load tests leave every seat sold, so the smoke test then fails at step 3. Reset with:
```bash
kubectl -n ticketrush exec postgres-0 -c postgres -- psql -U ticketrush -d ticketrush -c "update seats set status='AVAILABLE', customer=null"
```

## 5. Milestones
| # | Topic | Status | Notes |
|---|---|---|---|
| M1 | App, Docker, Compose, Jenkins CI | Done: Jenkins as code in `infra/jenkins/` (http://localhost:8081, admin password in git-ignored `infra/jenkins/.env`), build #6 green | `Jenkinsfile`: helm lint → gitleaks → Trivy IaC → build → Trivy image → integration test → push |
| UI | React frontend redesign (dark theme, live seat map polling 3 s, booking panel, toasts, responsive); screenshots `docs/images/` taken with Playwright in Docker | Done |
| M2 | Kubernetes + Helm on kind | Done | zero-downtime 256/0, NetworkPolicy, PDB, PVC |
| M3 | Argo CD GitOps | Done | self-heal, release, rollback by `git revert` |
| M4 | HPA + k6 load test | Done | p95 2.34 s → 384 ms, 234 req/s |
| M5 | Prometheus/Grafana/Alertmanager | Done except Loki | DB down → alert in ~1m40s. Telegram message in ~2.5 min (2026-12-28). Loki left out on purpose |
| M6 | Terraform AWS (VPC, EKS, RDS, ECR, Budget) | Code validated, **not applied** | on hold (cost) |
| M7 | DevSecOps | Mostly done | Trivy 78 → 0 CVEs, gitleaks, read-only root FS, .NET 10 LTS. Not done: SonarQube, Sealed Secrets |
| M8 | Velero DR, chaos, runbooks, post-mortems | Done | RTO 39 s; node-down 22/50 → 1/~300 errors; DB SPOF documented |
| On-prem | kubeadm + containerd + Calico on VMware VMs | Done | 3 nodes; 50 buyers → 1 sale; rollout 370 requests, 0 errors; full power cycle recovers in 244 s (M9) |

## 6. Current state and next steps (2026-12-27)

### 6.1 On-prem kubeadm lab on VMware (AWS stays on hold)
**Shared with ClinicUp.** The `../clinicup` project uses the same VMware Workstation and the same NAT network (VMnet8). Rules:
- **Install VMware once, with ClinicUp's script**: `../clinicup/scripts/workstation/install-vmware.ps1` (see `../clinicup/docs/setup/02-vmware.md`). It also pins VMnet8 to `192.168.77.0/24`. Do **not** run this repo's `infra/onprem/vmware/Install-Workstation.ps1` as well; it is kept only as a fallback.
- **IP plan on VMnet8**: ClinicUp owns `.10–.32` (VIP .10, lb .11/.12, app .21/.22, db .31/.32). TicketRush uses **`.41–.43`** (`vmware/lab.psd1`).
- **RAM**: the host has 16 GB. ClinicUp needs ~6.5 GB and TicketRush ~6 GB: **run one lab at a time**. Docker Desktop can stay on if the kind cluster is stopped (`docker stop ticketrush-worker ticketrush-worker2 ticketrush-control-plane`; `docker start` brings it back).
- Never touch `D:\VMs\clinicup` (its VMs are linked clones of `template`).

**State: done and tested on 2026-12-27.** The VMs were deleted on 2026-12-28 to free the disk; rebuild them with `docs/setup/04-vmware-lab.md` (about 30 min). K8s v1.38.0, containerd 2.2.1, Calico v3.33.1.
- How to run it, results and incidents: `docs/learn/M9-kubeadm-onprem.md`. Scripts: `infra/onprem/README.md`.
- Limits: one control plane, one Postgres replica on node-local storage. Monitoring, Argo CD, Velero and HPA run on kind only.
- `New-LabVms.ps1`, `bootstrap-cluster.sh` and `deploy-app.sh` were run again from zero (new VMs) on 2026-12-27; see 6.2.

### 6.2 Other open items
- **Nothing of TicketRush is installed on the host since 2026-12-28** (kind cluster, VMs, Compose, Jenkins and images deleted on purpose). Rebuild with `docs/setup/`; Jenkins with `docs/learn/M1-docker-compose-jenkins.md`.
- **Blank-machine test** (the repo must always be enough for a newcomer with nothing installed): done on 2026-12-27 from a clean clone. Steps 01-02: smoke test PASS. Step 03 on a new kind cluster: smoke test PASS, rollout 271 requests with 0 failed, Grafana and Prometheus up, Argo CD Synced/Healthy, data kept. Step 04 with new VMs, including the Ubuntu download: 28 min, smoke test PASS, rollout 332 requests with 0 failed; after a full stop and start the app was back in 49 s with its data. **Not tested:** installing the tools and VMware on an empty Windows. The kind node image, the build cache and the app images were already on the host, so a first run takes longer. To repeat, use another cluster name, other host ports and another `VmRoot`; run it when the ClinicUp lab is off (about 6 GB of RAM).
- Jenkins: done. Trigger a build with POST `/job/ticketrush/job/main/build`. On slow internet, preload images into dind: `docker save <img> | docker exec -i jenkins-docker-1 docker load`.
- Telegram alerts: done on 2026-12-28 on kind with a real database outage (`docs/setup/05-telegram-alerts.md`). The bot still exists, but the cluster that held the token was deleted; get the token again from @BotFather, `/mybots`.
- AWS `terraform apply`: on hold (cost).
- Out of scope on purpose: section 9.

### 6.3 Related work outside this repo
- `../clinicup` (https://github.com/dungnt9/clinic-booking-ha): second portfolio project. It shares the VMware lab (6.1).

## 7. Key decisions and why
| Decision | Reason |
|---|---|
| Jenkins as CI | common in Vietnamese companies |
| kind first, kubeadm later | fast feedback on a laptop; kubeadm teaches the internals |
| Image tags = commit SHA, written to Git | immutable releases, rollback = `git revert` |
| Release picks an image from the registry, never builds | the image that runs is the image CI scanned |
| Jenkins does not write to Git or to the cluster | fewer credentials in CI; a person decides when to release |
| `/readyz` checks the DB, `/healthz` checks nothing | liveness must not restart pods because a dependency is down |
| Probe timeout 3 s, Postgres CPU request 500m | M4 cascading-failure incident |
| Grafana pinned 12.4.18 | 13.4 never started on kind (M5 incident) |
| SeaweedFS instead of MinIO | MinIO stopped publishing Docker images |
| pg_dump into an emptyDir for Velero | kind PVs are hostPath, which fs-backup skips (M8 incident) |
| 1 s connect timeout + retries in ingress and nginx | dead-node traffic post-mortem |

## 8. Where things are
- Learning notes: `docs/learn/M1..M9-*.md`
- Progress + incident log: `docs/DEVOPS_LEARNING_PROGRESS.md`
- Tool setup: `docs/setup/`
- Plan: `docs/ROADMAP.md`
- Notebook mapping and gaps: `docs/LEARNING_TO_PROJECT_MAPPING.md`, `docs/DEVOPS_KNOWLEDGE_GAPS.md`
- Ops: `docs/runbooks/`, `docs/postmortems/`
- Evidence: `loadtest/results/`

## 9. Scope: what is in, what is deliberately out (review 2026-12-26)
Rule: the stack must stay proportional to the business. TicketRush is 1 API, 1 SPA and 1 database. Every tool below answers a concrete problem of this app; anything that does not is left out on purpose. Being able to say *why not* is part of the interview story.

**Kept: each solves a real problem here**
| Tool | Problem it solves in TicketRush |
|---|---|
| Docker + Compose | same build everywhere; the CI integration test runs the real stack |
| Jenkins | CI with security gates |
| Trivy + gitleaks | found 78 real CVEs, and catches secrets in history; both run as plain containers, so no servers to run |
| Kubernetes + Helm | zero-downtime deploys and self-healing for a traffic spike |
| Argo CD | release = commit, rollback = `git revert`; replaces hand-run `helm upgrade` |
| HPA + metrics-server + k6 | the flash sale itself: scale on load, and prove it with numbers |
| Prometheus + Grafana + Alertmanager | know when the sale is failing (DB down → alert in ~1m40s) |
| Velero | restore a deleted namespace with its data (RTO 39 s) |
| Terraform | AWS design as code, validated, not applied because of its cost |
| kubeadm on VMware | the on-prem, prod-like environment (real nodes and networking) that kind only simulates |

**Deliberately not used (and the answer if asked)**
| Not used | Why |
|---|---|
| Loki / ELK | 3 services: `kubectl logs` plus Prometheus metrics are enough. Add log aggregation when there are more services than people can tail |
| SonarQube | one more server to run; analyzer warnings from the .NET SDK and Trivy cover what matters at this size |
| Sealed Secrets / External Secrets / Vault | there is one secret (DB password), generated at deploy time and never in Git. Revisit when there are several environments with shared secrets |
| Service mesh (Istio/Linkerd) | 2 hops; the dead-node issue was solved with nginx timeouts and retries |
| Kafka / Redis / queue | atomic SQL `UPDATE` already guarantees no double booking at 234 req/s; a queue would add failure modes, not fix one |
| CloudNativePG / DB replication in-cluster | the DB single-node risk is documented; the cloud answer is RDS Multi-AZ (already in Terraform) |
| cosign / Kyverno | single registry, single team; image scanning already gates the pipeline |

**Tests:** `app/booking-api.Tests` (xUnit v3, `WebApplicationFactory`, fake repository): 200/409/400, 50 concurrent requests → 1 winner, liveness vs readiness, /metrics. Run with `docker run --rm -v "$PWD/app":/src -w /src mcr.microsoft.com/dotnet/sdk:10.0-alpine dotnet test --project booking-api.Tests`. The real SQL guarantee is still checked by the integration test.
