#!/usr/bin/env bash
# Local stand-in for the CD half of the Jenkins pipeline (GitOps style):
#   build images tagged with the commit SHA -> make them available to the cluster
#   -> write the new tag into values-kind.yaml -> commit + push -> ArgoCD deploys.
# On a real cluster the "kind load" step is replaced by `docker push` to a registry.
set -euo pipefail
cd "$(dirname "$0")/.."

git diff --quiet && git diff --cached --quiet || { echo "Commit your changes first (tag must match a commit)"; exit 1; }
TAG=$(git rev-parse --short=7 HEAD)
VALUES=deploy/helm/ticketrush/values-kind.yaml

echo "==> build $TAG"
docker build -q -t ticketrush/booking-api:"$TAG" app/booking-api
docker build -q -t ticketrush/frontend:"$TAG" app/frontend
kind load docker-image ticketrush/booking-api:"$TAG" ticketrush/frontend:"$TAG" --name ticketrush

echo "==> bump image tags in $VALUES"
sed -i -E "s/^(    tag: ).*/\1$TAG/" "$VALUES"
git add "$VALUES"
git commit -q -m "deploy(kind): images $TAG"
git push -q origin HEAD
echo "==> pushed. ArgoCD polls Git every ~3 min; force it with:"
echo "    kubectl -n argocd annotate application ticketrush-kind argocd.argoproj.io/refresh=hard --overwrite"
