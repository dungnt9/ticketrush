# Cascading readiness failure under load
**Date:** 2026-12-26 · **Duration:** most of a 3-minute load test · **Severity:** high (would be a failed flash sale)

## Summary
A k6 flash-sale test at 100 req/s saturated the CPU. Postgres's `pg_isready` readiness probe exceeded its 1 s timeout. Postgres went NotReady, every booking-api pod then failed its DB-dependent `/readyz`, and the Service lost most of its endpoints.

## Impact
- p95 latency 2.34 s against an 800 ms target.
- Ready API pods dropped 6 → 3.
- 2,469 k6 iterations dropped.

## Timeline
| Time | Event |
|---|---|
| T+0 | Load ramps to 100 req/s; HPA scales 2 → 6 |
| T+~60s | `Readiness probe failed: pg_isready ... timed out after 1s` on postgres-0 |
| T+~60s | booking-api pods report `/readyz` 503 and leave the Service |
| T+3m | Test ends; pods recover by themselves |

## Root cause
Two things together:
1. The probe timeout (1 s, the Kubernetes default) was shorter than normal latency under contention.
2. Postgres had a CPU request of only 100m, so the scheduler did not protect it from the API pods.

Readiness that depends on a shared dependency turns one slow database into an outage of every replica.

## What went well / wrong / lucky
- **Went well:** `kubectl get events` and the HPA CSV showed the mechanism right away.
- **Went wrong:** default probe settings were never questioned.
- **Lucky:** this was found in a load test, not during a sale.

## Action items (all done)
- Probe `timeoutSeconds: 3` everywhere.
- Postgres CPU request raised to 500m.
- 2 s cache on the event list, and connection pool sized (15 × 6 < 100).

**Result:** p95 384 ms, 0 % errors, 234 req/s. Details in `docs/learn/M4-autoscaling-loadtest.md`.
