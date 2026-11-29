#!/usr/bin/env bash
# Delete the local practice cluster (and everything in it).
set -euo pipefail
kind delete cluster --name campus
