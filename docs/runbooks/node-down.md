# Runbook: a worker node is down

**Symptoms:**
- `kubectl get nodes` shows `NotReady`.
- Short spike of 502/504, or the alert `BookingApiHigh5xxRate`.
- If the node hosts `postgres-0`: `PostgresNotReady` fires and the whole app returns errors.

## 1. Which node, and what ran on it?
```bash
kubectl get nodes
kubectl get pods -A -o wide --field-selector spec.nodeName=<node>
```

## 2. Stateless pods (booking-api, frontend)
No action needed:
- Other replicas serve traffic (topologySpread + PDB).
- After about 40–50 s the node is marked NotReady and its endpoints are removed.
- Until then, the 1 s connect timeouts with retries in ingress-nginx and frontend nginx hide the dead pods. Measured result: 1 failure in about 300 requests.

After 5 minutes (default `tolerationSeconds: 300`), the pods are evicted and recreated elsewhere.

## 3. postgres-0 was on that node
The volume is node-local (kind local-path). **Postgres cannot move**, so the app is down until the node is back.
1. Bring the node back. Lab: `docker start <node>`. Cloud: reboot or replace the instance.
2. If the node is gone for good, restore onto another node: [restore-database.md](restore-database.md). Data since the last backup is lost.

## 4. After recovery
- `kubectl get nodes` shows Ready, and `./scripts/smoke-test.sh` passes.
- Check that the HPA and PDB are back to normal: `kubectl -n ticketrush get hpa,pdb`.
- Write a post-mortem if users were affected ([template](../postmortems/README.md)).
