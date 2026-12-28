#!/usr/bin/env bash
# Release (GitOps): deploy an image that Jenkins has already scanned, tested and pushed.
#   ./scripts/release-kind.sh            newest commit whose images are in the registry
#   ./scripts/release-kind.sh 1a2b3c4    a given commit
# It never builds. It writes the tag into values-kind.yaml, commits and pushes; Argo CD deploys.
# Rollback: git revert <release commit> && git push
set -euo pipefail
cd "$(dirname "$0")/.."
REGISTRY=http://localhost:5001
VALUES=deploy/helm/ticketrush/values-kind.yaml

digest() {   # digest <image> <tag>: prints sha256:..., fails when the tag does not exist
  curl -fsSI -H 'Accept: application/vnd.oci.image.index.v1+json, application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json' \
    "$REGISTRY/v2/ticketrush/$1/manifests/$2" 2>/dev/null | tr -d '\r' | awk 'tolower($1)=="docker-content-digest:" {print $2}' | grep .
}
released() { digest booking-api "$1" >/dev/null && digest frontend "$1" >/dev/null; }

curl -fsS "$REGISTRY/v2/" >/dev/null || { echo "Registry is down: docker compose -f infra/registry/docker-compose.yml up -d"; exit 1; }
[ "$(git branch --show-current)" = main ] || { echo "Release from main (Argo CD reads main)"; exit 1; }
git diff --quiet && git diff --cached --quiet || { echo "Commit or stash your changes first"; exit 1; }

TAG="${1:-}"
if [ -z "$TAG" ]; then
  for sha in $(git log -20 --format=%H); do
    released "${sha:0:7}" && { TAG="${sha:0:7}"; break; }
  done
fi
[ -n "$TAG" ] && released "$TAG" || { echo "No image for '${TAG:-the last 20 commits}' in the registry: wait for a green Jenkins build on main"; exit 1; }

for img in booking-api frontend; do echo "$img:$TAG $(digest "$img" "$TAG")"; done
sed -i -E "s/^(    tag: ).*/\1$TAG/" "$VALUES"
git diff --quiet -- "$VALUES" && { echo "$TAG is already released"; exit 0; }
git add "$VALUES"
git commit -q -m "Release $TAG to kind"
git push -q origin main
echo "Pushed. Argo CD polls Git every ~3 min; force it with:"
echo "  kubectl -n argocd annotate application ticketrush-kind argocd.argoproj.io/refresh=hard --overwrite"
