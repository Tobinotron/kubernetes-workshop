#!/usr/bin/env bash
# Create the local practice cluster, load the images, and pre-deploy the
# database into one team namespace (default: team-01).
#   ./scripts/kind-up.sh            # namespace team-01
#   NS=team-02 ./scripts/kind-up.sh # another namespace on the same cluster
set -euo pipefail
cd "$(dirname "$0")/.."
. scripts/config.sh
NS="${NS:-team-01}"

if ! kind get clusters 2>/dev/null | grep -qx campus; then
  kind create cluster --config scripts/kind-config.yaml
fi
# Always work on the local cluster, even if kubectl last pointed at GKE.
kubectl config use-context kind-campus >/dev/null

if ! kubectl -n kube-system get deployment metrics-server >/dev/null 2>&1; then
  ./scripts/install-metrics-server.sh
fi

./scripts/build-images.sh
for tag in v1 v2 v3; do
  kind load docker-image "$IMAGE:$tag" --name campus
done

kubectl create namespace "$NS" --dry-run=client -o yaml | kubectl apply -f -
./scripts/deploy-db.sh "$NS"


echo
echo "Ready. Run:  export NS=$NS"
