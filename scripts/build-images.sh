#!/usr/bin/env bash
# Build the three teaching images from the same source, for this computer's CPU
# (local kind cluster). For GKE use push-images.sh, which builds for both CPU types
# and uploads to Artifact Registry.
#   v1  healthy, blue
#   v2  healthy, green  (the "good" release)
#   v3  readiness never succeeds (the "bad" release; don't tell students in advance)
#
# The images get their full Artifact Registry name (see config.sh), the same name the
# manifests use, so the manifests work unchanged on kind and on GKE.
set -euo pipefail
cd "$(dirname "$0")/.."
. scripts/config.sh
cd app

docker build -t "$IMAGE:v1" --build-arg APP_VERSION=v1 --build-arg APP_COLOR='#2563eb' .
docker build -t "$IMAGE:v2" --build-arg APP_VERSION=v2 --build-arg APP_COLOR='#16a34a' .
docker build -t "$IMAGE:v3" --build-arg APP_VERSION=v3 --build-arg APP_COLOR='#9333ea' \
  --build-arg APP_FAULT=never-ready .

docker images "$IMAGE"
