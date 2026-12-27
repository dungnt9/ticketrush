#!/usr/bin/env bash
# Records HPA state every 10s while a load test runs, as CSV evidence for the report.
# Usage: bash scripts/watch-hpa.sh [duration_seconds] > loadtest/results/hpa-<date>.csv
set -euo pipefail
DURATION="${1:-330}"
NS="${NS:-ticketrush}"
END=$(( $(date +%s) + DURATION ))

echo "time,current_cpu_percent,desired_replicas,current_replicas,ready_pods"
while [ "$(date +%s)" -lt "$END" ]; do
  HPA=$(kubectl -n "$NS" get hpa booking-api \
    -o jsonpath='{.status.currentMetrics[0].resource.current.averageUtilization},{.status.desiredReplicas},{.status.currentReplicas}')
  READY=$(kubectl -n "$NS" get deploy booking-api -o jsonpath='{.status.readyReplicas}')
  echo "$(date +%H:%M:%S),${HPA},${READY}"
  sleep 10
done
