# Database pinned to a single node
**Date:** 2026-12-26 · **Duration:** ~100 s (until the node was restarted) · **Severity:** critical

## Summary
A chaos test stopped `ticketrush-worker`, the node running `postgres-0`. The whole application failed until the node came back.

## Impact
- 100 % of requests failed (`0 ok / 50 failed`) for the whole time the node was down.
- About 40 s more of partial errors after the node returned.
- Recorded in `loadtest/results/chaos-postgres-node-down.txt`.

## Root cause
The database volume is a kind local-path PV: a directory on one node. Kubernetes cannot reschedule a StatefulSet pod away from its node-local volume, so one node is a single point of failure for every booking. This was a known trade-off of the lab setup, and the test proved what it costs.

## What went well
- `PostgresNotReady` fired (M5). Booking-api pods correctly reported not-ready and did not serve half-broken responses.
- After restart, recovery needed no manual steps.

## Action items
| Action | Status |
|---|---|
| Nightly Velero backup with pg_dump, restore script (RTO 39 s, RPO ≤ 24 h) | Done |
| Runbook `docs/runbooks/node-down.md` | Done |
| AWS: managed RDS (`infra/terraform/envs/dev/rds.tf`), `db_multi_az = true` for automatic failover to a standby in another AZ | Code ready, not applied |
| Lab alternative: CloudNativePG operator with a streaming replica | Not started |

Note: EBS volumes are also bound to one AZ, so moving to EKS with a StatefulSet alone would not fix this. Managed Multi-AZ, or replication, does.
