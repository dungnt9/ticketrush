# Post-mortems

Blameless format, adapted from the Google SRE book (chapter 15, "Postmortem Culture"). These come from real incidents found while building this project on the kind lab.

| Date | Title | Impact |
|---|---|---|
| 2026-12-26 | [Cascading readiness failure under load](2026-12-26-cascading-readiness-failure.md) | p95 2.34 s, Ready pods 6 → 3 |
| 2026-12-26 | [Requests to a dead node](2026-12-26-dead-node-traffic.md) | 44 % errors for ~50 s |
| 2026-12-26 | [Database pinned to a single node](2026-12-26-database-single-node.md) | 100 % errors while the node was down |

## Template
```
# <title>
Date / Duration / Severity
## Summary          (2-3 sentences)
## Impact           (who, how much, how long — numbers)
## Timeline         (UTC, detection -> mitigation -> resolution)
## Root cause       (the mechanism, not a person)
## What went well / what went wrong / where we got lucky
## Action items     (owner, status, link to the commit)
```
