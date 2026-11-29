#!/usr/bin/env bash
# Checks the student Role and the node-reader ClusterRole: what a pair may and may
# not do. Uses impersonation of the student ServiceAccount (admin context required).
#   bash tests/test-student-role.sh
set -u
. "$(dirname "$0")/lib.sh"
cd "$REPO"
NS=team-01
SA=system:serviceaccount:$NS:student
AS="--as=$SA"

section "setup (admin)"
kubectl apply -n $NS -f k8s/rbac/student-role.yaml >/dev/null || { echo "  FAIL  apply student-role.yaml"; exit 1; }
kubectl apply -f k8s/rbac/student-node-reader.yaml >/dev/null || { echo "  FAIL  apply student-node-reader.yaml"; exit 1; }
kubectl -n $NS create serviceaccount student --dry-run=client -o yaml | kubectl apply -f - >/dev/null
kubectl -n $NS create rolebinding student --role=student --serviceaccount=$NS:student --dry-run=client -o yaml | kubectl apply -f - >/dev/null
kubectl create clusterrolebinding student-node-reader-$NS --clusterrole=student-node-reader --serviceaccount=$NS:student --dry-run=client -o yaml | kubectl apply -f - >/dev/null
kubectl -n kube-node-lease create rolebinding student-$NS --clusterrole=student-node-lease-reader --serviceaccount=$NS:student --dry-run=client -o yaml | kubectl apply -f - >/dev/null || { echo "  FAIL  lease rolebinding"; exit 1; }
echo "  applied"

section "allowed in own namespace"
expect_yes "list pods"            kubectl auth can-i list pods -n $NS $AS
expect_yes "exec into pods"       kubectl auth can-i create pods --subresource=exec -n $NS $AS
expect_yes "port-forward"         kubectl auth can-i create pods --subresource=portforward -n $NS $AS
expect_yes "read logs"            kubectl auth can-i get pods --subresource=log -n $NS $AS
expect_yes "patch deployments"    kubectl auth can-i patch deployments.apps -n $NS $AS
expect_yes "create configmaps"    kubectl auth can-i create configmaps -n $NS $AS
expect_yes "get secrets"          kubectl auth can-i get secrets -n $NS $AS
expect_yes "create hpa"           kubectl auth can-i create horizontalpodautoscalers.autoscaling -n $NS $AS
expect_yes "create jobs"          kubectl auth can-i create jobs.batch -n $NS $AS
expect_yes "create netpol"        kubectl auth can-i create networkpolicies.networking.k8s.io -n $NS $AS
expect_yes "top pods"             kubectl auth can-i list pods.metrics.k8s.io -n $NS $AS
expect_yes "read roles"           kubectl auth can-i get roles.rbac.authorization.k8s.io -n $NS $AS
expect_yes "list nodes"           kubectl auth can-i list nodes $AS
expect_yes "node leases"          kubectl auth can-i get leases.coordination.k8s.io -n kube-node-lease $AS

section "denied"
expect_no  "delete pvc"           kubectl auth can-i delete persistentvolumeclaims -n $NS $AS
expect_no  "delete statefulset"   kubectl auth can-i delete statefulsets.apps -n $NS $AS
expect_no  "write secrets"        kubectl auth can-i update secrets -n $NS $AS
expect_no  "create pods directly" kubectl auth can-i create pods -n $NS $AS
expect_no  "other namespace"      kubectl auth can-i list pods -n team-02 $AS
expect_no  "kube-system"          kubectl auth can-i list pods -n kube-system $AS
expect_no  "delete nodes"         kubectl auth can-i delete nodes $AS
expect_no  "list pvs"             kubectl auth can-i list persistentvolumes $AS
expect_no  "pods in all ns"       kubectl auth can-i list pods --all-namespaces $AS
expect_no  "leases elsewhere"     kubectl auth can-i get leases.coordination.k8s.io -n kube-system $AS
expect_no  "create rolebindings"  kubectl auth can-i create rolebindings.rbac.authorization.k8s.io -n $NS $AS

done_ok
