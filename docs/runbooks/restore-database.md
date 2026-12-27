# Runbook: restore the ticketrush namespace and database from backup

**When:** data loss or corruption, namespace deleted, or a bad migration.
**Target:** RTO < 5 min (measured: 39 s on kind). RPO = time since the last backup (nightly, 02:00 ICT, kept 7 days).

## 1. Assess (1 min)
```bash
kubectl -n ticketrush get pods,pvc            # what is left?
kubectl -n velero get backups --sort-by=.metadata.creationTimestamp   # choose the latest Completed backup
kubectl -n velero get backup <name> -o jsonpath='{.status.phase} {.status.hookStatus}'
```
Choose a backup taken **before** the incident. Its phase must be `Completed` and `hooksAttempted: 1` (the pg_dump ran).

## 2. Remove what is broken (only if the namespace still exists)
```bash
kubectl delete namespace ticketrush --wait=true
```
Velero does not overwrite existing objects; a restore into a half-broken namespace skips them.

## 3. Restore
```bash
./scripts/dr-restore.sh <backup-name>
```
The script:
1. Pauses Argo CD auto-sync. Without this, Argo CD recreates the namespace with an **empty** database before the restore lands.
2. Creates the Velero Restore.
3. Runs `pg_restore --clean` from `/backup/ticketrush.dump`.
4. Waits for the Deployments.
5. Resumes auto-sync.

## 4. Verify
```bash
./scripts/smoke-test.sh http://ticketrush.localtest.me:8090
kubectl -n ticketrush exec postgres-0 -c postgres -- psql -U ticketrush -d ticketrush -c "select status, count(*) from seats group by 1"
kubectl -n argocd get application ticketrush-kind     # Synced / Healthy
```
Compare the seat counts with what the business expects. Bookings made after the backup are lost (RPO) and must be reconciled from payment records.

## Why a dump and not the volume
kind's local-path PVs are `hostPath`, which Velero file-system backup skips (incident 2026-12-26). A pre-backup hook writes `pg_dump -Fc` into an `emptyDir`, and Velero copies that. On EKS, use EBS CSI snapshots or, better, RDS automated backups with point-in-time recovery.
