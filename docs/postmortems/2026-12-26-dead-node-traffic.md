# Requests routed to a dead node
**Date:** 2026-12-26 · **Duration:** ~50 s · **Severity:** medium

## Summary
During a chaos test, `docker stop ticketrush-worker2` killed the node that hosted one booking-api pod. For about 50 s, 44 % of requests failed, although a healthy replica was running on the other node.

## Impact
22 of 50 requests failed in the first measurement window. Recorded in `loadtest/results/chaos-worker2-down.txt`.

## Timeline
| t (s) | Event |
|---|---|
| 19 | Node stopped |
| 19–~70 | 22 / 50 failed (client timeout 2 s) |
| ~70 | Node marked NotReady, endpoints removed, errors stop |

## Root cause
When a node dies, no kubelet is left to fail the readiness probe. The pod's IP stays in the Service endpoints until the node controller marks the node NotReady (about 40–50 s). Two hops each kept connecting to the dead IP:
- ingress-nginx → frontend pod, with a 5 s default connect timeout.
- frontend nginx → booking-api Service, where kube-proxy picks an endpoint at random and nginx does not retry.

Readiness probes protect against sick pods, not against dead nodes.

## Action items (done)
1. frontend nginx: `proxy_connect_timeout 1s`, `proxy_next_upstream error timeout`, 3 tries. The Service is listed 3 times so that each retry opens a new connection that kube-proxy balances again.
   - nginx never retries POST, so a reservation cannot be sent twice.
   - Re-test: 14 / 50 failures remained, now caused by the ingress hop.
2. Ingress annotations: `proxy-connect-timeout: "1"` and next-upstream retries.
   - Re-test with the dead node hosting 1 frontend and 2 API pods: **1 failure in ~300 requests**.

Files: `loadtest/results/chaos-worker2-down-after-*.txt`.

## Follow-ups (not done)
- A service mesh or EndpointSlice-aware load balancing would remove the need for the duplicated upstream trick.
