#!/usr/bin/env bash
# Build the three teaching images from the same source:
#   v1  healthy, blue
#   v2  healthy, green  (the "good" release)
#   v3  readiness never succeeds (the "bad" release; don't tell students in advance)
set -euo pipefail
cd "$(dirname "$0")/../app"

docker build -t campus-feedback:v1 --build-arg APP_VERSION=v1 --build-arg APP_COLOR='#2563eb' .
docker build -t campus-feedback:v2 --build-arg APP_VERSION=v2 --build-arg APP_COLOR='#16a34a' .
docker build -t campus-feedback:v3 --build-arg APP_VERSION=v3 --build-arg APP_COLOR='#9333ea' \
  --build-arg APP_FAULT=never-ready .

docker images campus-feedback
