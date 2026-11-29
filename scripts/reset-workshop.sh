#!/usr/bin/env bash
# Back to the very start: restore the lab manifests (k8s/) to the last Git
# commit, then reset the team namespace to the start of Lab 1 (database kept).
#
#   ./scripts/reset-workshop.sh                # files + namespace team-01
#   NS=team-02 ./scripts/reset-workshop.sh     # files + another namespace
#   ./scripts/reset-workshop.sh --files-only   # only the manifests, cluster untouched
#
# "The start" is the last commit. To make a manifest change permanent, commit it:
#   git commit -am "Describe the change"
set -euo pipefail
cd "$(dirname "$0")/.."

FILES_ONLY=false
case "${1:-}" in
  --files-only) FILES_ONLY=true ;;
  "") ;;
  *) echo "usage: [NS=team-XX] $0 [--files-only]" >&2; exit 2 ;;
esac

# 1. Manifests
changed=$(git status --porcelain -- k8s/)
if [ -z "$changed" ]; then
  echo "Manifests: already at the start, nothing to restore."
else
  echo "Manifests: restoring these files to the last commit:"
  git --no-pager diff --stat HEAD -- k8s/
  git restore --source=HEAD --staged --worktree -- k8s/
  # New files the labs didn't ship with (e.g. a student's own test.yaml) are kept:
  git status --porcelain -- k8s/ | sed 's/^/  kept (untracked): /'
fi

# 2. Cluster
if [ "$FILES_ONLY" = true ]; then
  echo "Cluster: skipped (--files-only)."
  exit 0
fi
export NS="${NS:-team-01}"
echo
echo "Cluster: resetting namespace $NS to the start of Lab 1 (database kept) ..."
./scripts/reset-lab.sh
