#!/usr/bin/env bash
# Create (or reuse) the GKE cluster and prepare team namespaces with their database.
# Instructor only. COSTS MONEY while the cluster exists: run gke-down.sh when you stop.
#
#   ./scripts/gke-up.sh                          # practice: 2 small nodes, namespace team-01
#   ./scripts/gke-up.sh team-01 team-02          # several namespaces
#   NODES=4 MACHINE=e2-standard-4 ./scripts/gke-up.sh team-01 team-02 ...   # workshop size
#
# Steps: images in Artifact Registry (pushes them if missing) -> cluster (zonal, Dataplane V2
# for NetworkPolicy) -> kubectl credentials -> namespaces -> database per namespace.
set -euo pipefail
cd "$(dirname "$0")/.."
. scripts/config.sh
TEAMS=("$@"); [ ${#TEAMS[@]} -gt 0 ] || TEAMS=(team-01)

command -v gcloud >/dev/null || { echo "gcloud not found: brew install --cask gcloud-cli" >&2; exit 1; }
command -v gke-gcloud-auth-plugin >/dev/null \
  || { echo "missing: gcloud components install gke-gcloud-auth-plugin" >&2; exit 1; }

echo "== Images"
if gcloud artifacts docker images describe "$IMAGE:v3" --project "$PROJECT" >/dev/null 2>&1; then
  echo "already in $REGISTRY"
else
  ./scripts/push-images.sh
fi

echo "== Cluster $CLUSTER in $ZONE"
if gcloud container clusters describe "$CLUSTER" --zone "$ZONE" --project "$PROJECT" >/dev/null 2>&1; then
  echo "exists, reusing it"
else
  echo "creating: $NODES x $MACHINE (takes 5-10 minutes)"
  gcloud container clusters create "$CLUSTER" --project "$PROJECT" --zone "$ZONE" \
    --num-nodes "$NODES" --machine-type "$MACHINE" \
    --disk-type pd-balanced --disk-size 50 \
    --enable-dataplane-v2 \
    --release-channel regular \
    --labels purpose=k8s-workshop
fi
gcloud container clusters get-credentials "$CLUSTER" --zone "$ZONE" --project "$PROJECT"
kubectl config use-context "$CONTEXT" >/dev/null
kubectl get nodes -o wide

echo "== Namespaces and databases"
for ns in "${TEAMS[@]}"; do
  kubectl create namespace "$ns" --dry-run=client -o yaml | kubectl apply -f - >/dev/null
done
./scripts/deploy-db.sh "${TEAMS[@]}"

echo
echo "Ready. kubectl now points at GKE ($CONTEXT)."
echo "Run:  export NS=${TEAMS[0]}"
echo "When you stop for the day:  ./scripts/gke-down.sh"
