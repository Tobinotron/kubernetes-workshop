#!/usr/bin/env bash
# Build the three teaching images for BOTH CPU types (amd64 for GKE nodes, arm64 for
# Apple Silicon) and upload them to Artifact Registry. Instructor only (needs gcloud
# and push rights). Creates the registry repository on first use.
#   ./scripts/push-images.sh
set -euo pipefail
cd "$(dirname "$0")/.."
. scripts/config.sh

if ! gcloud artifacts repositories describe workshop --location "$REGION" --project "$PROJECT" >/dev/null 2>&1; then
  gcloud artifacts repositories create workshop --repository-format=docker \
    --location "$REGION" --project "$PROJECT" --description "Kubernetes workshop images"
fi
gcloud auth configure-docker "${REGION}-docker.pkg.dev" --quiet >/dev/null 2>&1

cd app
build() {
  docker buildx build --platform linux/amd64,linux/arm64 --push -t "$IMAGE:$1" \
    --build-arg APP_VERSION="$1" --build-arg APP_COLOR="$2" ${3:+--build-arg APP_FAULT=$3} .
}
build v1 '#2563eb'
build v2 '#16a34a'
build v3 '#9333ea' never-ready

gcloud artifacts docker images list "$REGISTRY" --include-tags --filter='tags:*' --project "$PROJECT" \
  --format='table(package.basename(),tags,version.basename():label=DIGEST)'
