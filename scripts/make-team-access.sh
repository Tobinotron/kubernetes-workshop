#!/usr/bin/env bash
# Create (or refresh) one access file per pair: a kubeconfig with a short-lived token
# for the ServiceAccount "student" in the pair's namespace. Run it with admin access,
# on the workshop morning, then email each pair its file.
#
#   ./scripts/make-team-access.sh team-01 team-02 ...           # 12 h tokens
#   ./scripts/make-team-access.sh team-01 --duration 3h
#   ./scripts/make-team-access.sh team-01 --revoke               # cut a pair off now
#
# Per namespace it: enforces Pod Security "baseline", allows only ClusterIP Services
# (k8s/rbac/team-service-policy.yaml), limits it to 15 Pods (k8s/rbac/team-quota.yaml),
# applies the Role (k8s/rbac/student-role.yaml) and the node-reader ClusterRole, binds
# both to the ServiceAccount "student" (plus read access to node heartbeats in
# kube-node-lease), issues a token and writes access/<namespace>.kubeconfig.
# Students:  export KUBECONFIG=~/<namespace>.kubeconfig
set -euo pipefail
cd "$(dirname "$0")/.."

usage() {
  sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'
  exit 2
}

DURATION=12h
REVOKE=false
NAMESPACES=()
while [ $# -gt 0 ]; do
  case "$1" in
    --duration) DURATION="${2:?--duration needs a value, e.g. 12h}"; shift 2 ;;
    --revoke) REVOKE=true; shift ;;
    -h|--help) usage ;;
    -*) echo "unknown option: $1" >&2; usage ;;
    *) NAMESPACES+=("$1"); shift ;;
  esac
done
[ ${#NAMESPACES[@]} -gt 0 ] || usage

# Check every namespace first, so a typo changes nothing at all.
for ns in "${NAMESPACES[@]}"; do
  if ! err="$(kubectl get namespace "$ns" 2>&1 >/dev/null)"; then
    if printf '%s' "$err" | grep -q NotFound; then
      echo "namespace $ns not found (nothing was changed)" >&2
    else
      echo "cannot check namespace $ns (nothing was changed). Run this with admin access. kubectl said:" >&2
      echo "  $err" >&2
    fi
    exit 1
  fi
done

mkdir -p access

if [ "$REVOKE" = true ]; then
  for ns in "${NAMESPACES[@]}"; do
    kubectl -n "$ns" delete serviceaccount student --ignore-not-found >/dev/null
    kubectl -n "$ns" delete rolebinding student --ignore-not-found >/dev/null
    kubectl delete clusterrolebinding "student-node-reader-$ns" --ignore-not-found >/dev/null
    kubectl -n kube-node-lease delete rolebinding "student-$ns" --ignore-not-found >/dev/null
    rm -f "access/$ns.kubeconfig"
    echo "revoked: $ns (all its tokens are invalid now)"
  done
  exit 0
fi

# Cluster address and CA from the instructor's current context.
CLUSTER_NAME="$(kubectl config view --minify -o jsonpath='{.clusters[0].name}')"
SERVER="$(kubectl config view --minify -o jsonpath='{.clusters[0].cluster.server}')"
CA_DATA="$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].cluster.certificate-authority-data}')"
if [ -z "$CA_DATA" ]; then
  CA_FILE="$(kubectl config view --minify --raw -o jsonpath='{.clusters[0].cluster.certificate-authority}')"
  CA_DATA="$(base64 < "$CA_FILE" | tr -d '\n')"
fi

kubectl apply -f k8s/rbac/student-node-reader.yaml >/dev/null
kubectl apply -f k8s/rbac/team-service-policy.yaml >/dev/null

ROWS=()
for ns in "${NAMESPACES[@]}"; do
  kubectl label namespace "$ns" pod-security.kubernetes.io/enforce=baseline \
    kubernetes-workshop/team=true --overwrite >/dev/null
  kubectl -n "$ns" apply -f k8s/rbac/team-quota.yaml >/dev/null
  kubectl -n "$ns" apply -f k8s/rbac/student-role.yaml >/dev/null
  kubectl -n "$ns" create serviceaccount student --dry-run=client -o yaml | kubectl apply -f - >/dev/null
  kubectl -n "$ns" create rolebinding student --role=student --serviceaccount="$ns:student" \
    --dry-run=client -o yaml | kubectl apply -f - >/dev/null
  kubectl create clusterrolebinding "student-node-reader-$ns" --clusterrole=student-node-reader \
    --serviceaccount="$ns:student" --dry-run=client -o yaml | kubectl apply -f - >/dev/null
  kubectl -n kube-node-lease create rolebinding "student-$ns" --clusterrole=student-node-lease-reader \
    --serviceaccount="$ns:student" --dry-run=client -o yaml | kubectl apply -f - >/dev/null

  TOKEN="$(kubectl -n "$ns" create token student --duration="$DURATION")"

  FILE="access/$ns.kubeconfig"
  rm -f "$FILE"
  (umask 077; : > "$FILE")
  kubectl config --kubeconfig "$FILE" set-cluster "$CLUSTER_NAME" --server="$SERVER" >/dev/null
  kubectl config --kubeconfig "$FILE" set "clusters.$CLUSTER_NAME.certificate-authority-data" "$CA_DATA" >/dev/null
  kubectl config --kubeconfig "$FILE" set-credentials "student@$ns" --token="$TOKEN" >/dev/null
  kubectl config --kubeconfig "$FILE" set-context "$ns" --cluster="$CLUSTER_NAME" --user="student@$ns" --namespace="$ns" >/dev/null
  kubectl config --kubeconfig "$FILE" use-context "$ns" >/dev/null

  # The token's own expiry time (JWT claim "exp"), shown in local time.
  EXPIRES="$(python3 -c '
import base64, json, sys, datetime
p = sys.argv[1].split(".")[1]
p += "=" * (-len(p) % 4)
exp = json.loads(base64.urlsafe_b64decode(p))["exp"]
print(datetime.datetime.fromtimestamp(exp).strftime("%Y-%m-%d %H:%M"))' "$TOKEN")"
  ROWS+=("$ns|$FILE|$EXPIRES")
done

echo
printf '%-12s %-30s %s\n' NAMESPACE FILE EXPIRES
for row in "${ROWS[@]}"; do
  IFS='|' read -r ns file exp <<< "$row"
  printf '%-12s %-30s %s\n' "$ns" "$file" "$exp"
done
echo
echo "Check one:  kubectl --kubeconfig ${ROWS[0]#*|}" | sed 's/|.*$/ auth can-i list pods/'
