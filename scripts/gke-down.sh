#!/usr/bin/env bash
# Delete everything on GKE that costs money, then check for leftovers.
# Instructor only.
#
#   ./scripts/gke-down.sh            # team namespaces (and their database disks) + cluster
#   ./scripts/gke-down.sh --images   # also delete the images in Artifact Registry
#
# The images are kept by default: they cost a few cents per month and save a rebuild.
set -euo pipefail
cd "$(dirname "$0")/.."
. scripts/config.sh
DELETE_IMAGES=false
case "${1:-}" in
  --images) DELETE_IMAGES=true ;;
  "") ;;
  *) echo "usage: $0 [--images]" >&2; exit 2 ;;
esac

if gcloud container clusters describe "$CLUSTER" --zone "$ZONE" --project "$PROJECT" >/dev/null 2>&1; then
  gcloud container clusters get-credentials "$CLUSTER" --zone "$ZONE" --project "$PROJECT" >/dev/null 2>&1
  kubectl config use-context "$CONTEXT" >/dev/null

  # Deleting the namespaces deletes their PVCs, and so the database disks. Deleting only
  # the cluster can leave those disks behind (and billing).
  echo "== Deleting team namespaces"
  TEAM_NS=$(kubectl get namespaces -o name | sed 's|namespace/||' | grep -E '^team-' || true)
  if [ -n "$TEAM_NS" ]; then
    # shellcheck disable=SC2086
    kubectl delete namespace $TEAM_NS --wait=true --timeout=300s
  fi
  echo "waiting for the database disks to be released ..."
  for _ in $(seq 1 60); do
    [ -z "$(kubectl get pv -o name 2>/dev/null)" ] && break
    sleep 5
  done
  kubectl get pv 2>/dev/null || true

  echo "== Deleting cluster $CLUSTER (takes a few minutes)"
  gcloud container clusters delete "$CLUSTER" --zone "$ZONE" --project "$PROJECT" --quiet
else
  echo "== Cluster $CLUSTER does not exist"
fi

if [ "$DELETE_IMAGES" = true ]; then
  echo "== Deleting the image repository"
  gcloud artifacts repositories delete workshop --location "$REGION" --project "$PROJECT" --quiet || true
fi

# Back to the local cluster, so the next kubectl command doesn't go to a deleted one.
if kubectl config get-contexts kind-campus >/dev/null 2>&1; then
  kubectl config use-context kind-campus >/dev/null
  echo "kubectl now points at the local kind cluster."
fi

echo
echo "== Leftover check (should all be empty)"
echo "-- clusters:"; gcloud container clusters list --project "$PROJECT" --format='table(name,location,status)'
echo "-- unattached disks (billed until deleted):"
gcloud compute disks list --project "$PROJECT" --filter='-users:*' --format='table(name,zone.basename(),sizeGb)'
echo "-- load balancer addresses:"
gcloud compute forwarding-rules list --project "$PROJECT" --format='table(name,region.basename(),IPAddress)'
