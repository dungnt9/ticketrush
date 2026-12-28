# TicketRush — Flash-sale ticketing platform on Kubernetes & AWS

A hands-on DevOps project: a small ticket-booking app (.NET 10 API + React) built to survive a **flash sale** — sudden traffic spikes, zero double-booking, zero-downtime deploys, and alerts when something breaks.

The app is intentionally small. The project is about **building, shipping, scaling, securing and operating** it.

> **New machine, nothing installed?** Follow [docs/setup](docs/setup/README.md) step by step (Vietnamese), then [docs/learn](docs/learn/README.md).
>
> Goals, working rules, current state and next steps: [docs/PROJECT_CONTEXT.md](docs/PROJECT_CONTEXT.md).

## Screenshots
<p>
  <img src="docs/images/ui-desktop.png" alt="TicketRush desktop: events, live seat map, booking panel" width="72%">
  <img src="docs/images/ui-mobile.png" alt="TicketRush mobile" width="22%">
</p>

## Why this problem
| Real-world requirement | How TicketRush addresses it |
|---|---|
| A seat must never be sold twice under heavy concurrency | Atomic conditional `UPDATE` in PostgreSQL; verified by a 50-parallel-request test |
| Traffic grows ×20 when sales open | HPA 2→6 pods under a k6 flash-sale test: 234 req/s, p95 384 ms, 0 errors ([all runs, including a failed one](docs/learn/M4-autoscaling-loadtest.md)) |
| Deploys must not drop requests | Readiness probes + RollingUpdate + PDB, verified under live traffic |
| Infrastructure must be reproducible | Terraform: VPC (3 AZ), EKS, RDS, ECR, budget alert — [infra/terraform](infra/terraform) |
| Vulnerable images must not reach production | Trivy gate in Jenkins; a release can only pick images that passed it |
| Operators must know before customers complain | Prometheus (ServiceMonitor) → Grafana dashboard-as-code → Alertmanager (M5) |

## Architecture (kind lab: Kubernetes + GitOps + monitoring + backup)
```
:8090 ─► ingress-nginx ─► frontend (2 pods, nginx non-root) ─/api─► booking-api (2 pods, .NET 10) ─► PostgreSQL StatefulSet + PVC
                                                                     NetworkPolicy: only booking-api may reach the DB
```
- Zero-downtime rollouts: DB-aware readiness probe, `maxUnavailable: 0`, `preStop`, PodDisruptionBudget, replicas spread across nodes
- Config in a ConfigMap; DB password in a Secret created at deploy time (never in Git)
- Packaged as a Helm chart: [deploy/helm/ticketrush](deploy/helm/ticketrush)
Target architecture and milestones: [docs/ROADMAP.md](docs/ROADMAP.md).

## Quick start (local)
Requirements: Docker Desktop (no .NET or Node SDK needed — everything builds in containers).
```bash
cp .env.example .env          # then set a strong POSTGRES_PASSWORD
docker compose up -d --build --wait
bash scripts/smoke-test.sh    # health + 50 concurrent buyers for one seat => exactly 1 wins
```
Open http://localhost:8088 (host port configurable via `FRONTEND_PORT`)

## Run on Kubernetes (local multi-node cluster)
Requirements: Docker, [kind](https://kind.sigs.k8s.io/), kubectl, Helm.
```bash
bash scripts/kind-up.sh                 # 1 control-plane + 2 workers, ingress-nginx, Helm install
bash scripts/smoke-test.sh http://ticketrush.localtest.me:8090
bash scripts/k8s-zero-downtime-test.sh  # continuous traffic during a rollout => 0 failed requests
kind delete cluster --name ticketrush   # teardown
```

### Tested scenarios
| Scenario | Result |
|---|---|
| 50 concurrent buyers, one seat | 1 success, 49 rejected (409) |
| 55,817 seats sold in 3 load tests | every sale matches one database row, none sold twice |
| Rolling restart under continuous traffic | 256 requests, 0 failures |
| Frontend pod connects directly to Postgres | blocked by NetworkPolicy |
| Delete the Postgres pod | data preserved (PVC) |
| `kubectl drain` a worker | pods rescheduled, API stays up |

Real incidents hit while building this, and how they were diagnosed: [M2](docs/learn/M2-kubernetes.md) (section 6), [M3](docs/learn/M3-gitops-argocd.md) (section 4).

**Operations:** [post-mortems](docs/postmortems/README.md) (cascading readiness failure, dead-node traffic, database SPOF) and [runbooks](docs/runbooks/) (restore from backup, node down). Learning notes per milestone: [docs/learn/](docs/learn/).

## GitOps with Argo CD
[deploy/argocd/ticketrush-kind.yaml](deploy/argocd/ticketrush-kind.yaml) keeps the cluster identical to `main`. A release ([release-kind.sh](scripts/release-kind.sh)) never builds: it picks an image that Jenkins pushed and changes its tag in `values-kind.yaml`; rollback is `git revert`. Tested: self-heal of manual drift, release via commit, rollback via revert.

**Tool versions and full setup: [docs/setup](docs/setup/README.md).**

| Endpoint | Purpose |
|---|---|
| `GET /api/events` | Events with available seat count |
| `GET /api/events/{id}/seats` | Seat map |
| `POST /api/seats/{id}/reserve` `{"customer":"..."}` | Reserve: 200 or 409 if taken |
| `GET /healthz` / `GET /readyz` | Liveness / readiness (checks DB) |
| `GET /metrics` | Prometheus metrics (internal) |

## CI/CD
[Jenkinsfile](Jenkinsfile): lint, secret scan and IaC scan → unit tests → build → Trivy scan (fails on fixable HIGH/CRITICAL) → concurrency test on the real stack → push to the registry, tagged with the commit SHA (main only).

## Repository layout
```
app/booking-api/   .NET 10 minimal API + multi-stage Dockerfile
app/frontend/      React (Vite) served by unprivileged nginx
deploy/helm/       Helm chart (files/init.sql: schema & seed data)
infra/kind/        local multi-node cluster definition
scripts/           smoke & concurrency tests
docs/              roadmap, learning notes, runbooks
```

## Project status
| Milestone | Status |
|---|---|
| M1 App, containers, Jenkins CI (configuration as code, green pipeline with security gates) | Done |
| M2 Kubernetes + Helm on kind | Done |
| On-prem kubeadm + Calico cluster on 3 VMware VMs (scripted with cloud-init, recovers from a full power cycle) | Done |
| M3 Argo CD GitOps (deploy = commit, rollback = git revert) | Done |
| M4 Autoscaling + load test (p95 2.34s → 384ms after tuning) | Done |
| M5 Monitoring + alerting (DB down → alert in ~1m40s) | Done |
| M6 AWS EKS with Terraform | Code validated; not applied yet |
| M7 DevSecOps: Trivy image + IaC (78 → 0 CVEs), gitleaks, read-only root FS | Done |
| M8 Velero DR (namespace deleted → restored in 39 s), node-failure chaos tests, runbooks, 3 post-mortems | Done |

Only items with test evidence are marked done.
