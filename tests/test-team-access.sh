#!/usr/bin/env bash
# Checks scripts/make-team-access.sh: the access file works and is self-contained,
# Pod Security baseline is enforced, refresh and revoke work, typos create nothing.
#   bash tests/test-team-access.sh          (about 1 minute)
#   SLOW=1 bash tests/test-team-access.sh   (adds the 11-minute token expiry check)
set -u
. "$(dirname "$0")/lib.sh"
cd "$REPO"
NS=team-01
KC="$REPO/access/$NS.kubeconfig"
SCRATCH=access-test

test_missing_namespace_fails_cleanly() {
  section "missing namespace"
  expect_no     "script fails"           ./scripts/make-team-access.sh team-1
  expect_output "says not found"         "not found" ./scripts/make-team-access.sh team-1
  expect_no     "no binding created"     kubectl get clusterrolebinding student-node-reader-team-1
  expect_no     "no file written"        test -e access/team-1.kubeconfig
}

test_wrong_identity_reports_real_error() {
  section "run with a student file by mistake"
  local out
  out="$(KUBECONFIG="$KC" ./scripts/make-team-access.sh $NS 2>&1)"
  expect_no     "not claimed missing"    sh -c "printf '%s' \"\$1\" | grep -q 'not found'" _ "$out"
  expect_output "real error shown"       "Forbidden" printf '%s' "$out"
  out="$(KUBECONFIG="$KC" ./scripts/restore-db.sh $NS "$(ls backups/*.sql | head -1)" 2>&1 < /dev/null || true)"
  expect_no     "restore: no false claim" sh -c "printf '%s' \"\$1\" | grep -q 'namespace .* not found'" _ "$out"
  expect_output "restore: real error"    "Forbidden" printf '%s' "$out"
}

test_creates_working_file() {
  section "creates a working file"
  expect_yes    "script succeeds"        ./scripts/make-team-access.sh $NS
  expect_yes    "file exists"            test -s "$KC"
  expect_yes    "can list own pods"      kubectl --kubeconfig "$KC" auth can-i list pods -n $NS
  expect_no     "no kube-system"         kubectl --kubeconfig "$KC" auth can-i list pods -n kube-system
  expect_yes    "get pods works"         kubectl --kubeconfig "$KC" get pods -n $NS
  expect_yes    "node-lease binding"     kubectl -n kube-node-lease get rolebinding student-$NS
  expect_output "describe node clean"    "Capacity" kubectl --kubeconfig "$KC" describe node campus-worker
  expect_no     "no forbidden in it"     sh -c "kubectl --kubeconfig '$KC' describe node campus-worker 2>&1 | grep -qi forbidden"
  expect_output "context namespace"      "$NS" kubectl --kubeconfig "$KC" config view --minify -o jsonpath='{.contexts[0].context.namespace}'
  expect_output "prints expiry table"    "EXPIRES" ./scripts/make-team-access.sh $NS
}

test_kubeconfig_is_self_contained() {
  section "self-contained file"
  expect_yes    "CA embedded"            grep -q certificate-authority-data "$KC"
  expect_no     "no file references"     grep -q -E 'certificate-authority:|client-certificate:|client-key:|tokenFile' "$KC"
  local dir; dir="$(mktemp -d)"
  cp "$KC" "$dir/copy.kubeconfig"
  expect_yes    "works from elsewhere"   sh -c "cd '$dir' && kubectl --kubeconfig copy.kubeconfig get pods -n $NS >/dev/null"
  rm -rf "$dir"
}

test_psa_label_set() {
  section "Pod Security label"
  expect_output "enforce=baseline"       "baseline" kubectl get ns $NS -o jsonpath='{.metadata.labels.pod-security\.kubernetes\.io/enforce}'
}

test_privileged_pod_rejected() {
  section "privileged Pods rejected"
  expect_output "privileged Pod"         'violates PodSecurity "baseline' \
    kubectl -n $NS run priv --image=europe-west3-docker.pkg.dev/k8s-workshop-11-12-2026/workshop/campus-feedback:v1 --image-pull-policy=IfNotPresent --privileged --dry-run=server
  expect_output "hostPath Pod"           'violates PodSecurity "baseline' sh -c "kubectl -n $NS apply --dry-run=server -f - <<'EOF'
apiVersion: v1
kind: Pod
metadata: {name: hostpath}
spec:
  containers: [{name: c, image: europe-west3-docker.pkg.dev/k8s-workshop-11-12-2026/workshop/campus-feedback:v1, imagePullPolicy: IfNotPresent}]
  volumes: [{name: host, hostPath: {path: /}}]
EOF"
  # As the student: the Deployment is accepted, but its Pods are refused.
  kubectl --kubeconfig "$KC" -n $NS apply -f - >/dev/null 2>&1 <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata: {name: priv, labels: {app: priv}}
spec:
  replicas: 1
  selector: {matchLabels: {app: priv}}
  template:
    metadata: {labels: {app: priv}}
    spec:
      containers:
        - name: c
          image: europe-west3-docker.pkg.dev/k8s-workshop-11-12-2026/workshop/campus-feedback:v1
          imagePullPolicy: IfNotPresent
          command: ["sleep", "3600"]
          securityContext: {privileged: true}
EOF
  local i
  for i in $(seq 1 15); do
    kubectl -n $NS get events --field-selector reason=FailedCreate 2>/dev/null | grep -q 'violates PodSecurity' && break
    sleep 1
  done
  expect_output "student's Pods refused" 'violates PodSecurity "baseline' kubectl -n $NS get events --field-selector reason=FailedCreate
  expect_output "no priv Pods exist"     "No resources found" kubectl -n $NS get pods -l app=priv
  kubectl -n $NS delete deployment priv --ignore-not-found >/dev/null
}

test_service_types_limited() {
  section "Services: ClusterIP only"
  expect_output "team label set"         "true" kubectl get ns $NS -o jsonpath='{.metadata.labels.kubernetes-workshop/team}'
  expect_output "LoadBalancer denied"    "ClusterIP" kubectl --kubeconfig "$KC" -n $NS create service loadbalancer lbtest --tcp=80:8080 --dry-run=server
  expect_output "NodePort denied"        "ClusterIP" kubectl --kubeconfig "$KC" -n $NS create service nodeport nptest --tcp=80:8080 --dry-run=server
  expect_output "externalIPs denied"     "externalIPs" sh -c "kubectl --kubeconfig '$KC' -n $NS apply --dry-run=server -f - <<'EOF'
apiVersion: v1
kind: Service
metadata: {name: extip}
spec:
  selector: {app: api}
  ports: [{port: 80, targetPort: 8080}]
  externalIPs: [203.0.113.10]
EOF"
  expect_yes    "ClusterIP allowed"      kubectl --kubeconfig "$KC" -n $NS create service clusterip cltest --tcp=80:8080 --dry-run=server
  expect_yes    "lab Service applies"    kubectl --kubeconfig "$KC" -n $NS apply --dry-run=server -f k8s/lab1/api.yaml
  expect_yes    "other ns unaffected"    kubectl -n team-02 create service loadbalancer lbtest --tcp=80:8080 --dry-run=server
}

test_postgres_admitted_under_baseline() {
  section "database still starts"
  kubectl -n $NS delete pod postgres-0 >/dev/null
  expect_yes    "postgres-0 Ready again" kubectl -n $NS wait --for=condition=Ready pod/postgres-0 --timeout=120s
}

test_refresh_is_idempotent() {
  section "refresh"
  expect_yes    "second run succeeds"    ./scripts/make-team-access.sh $NS
  expect_yes    "new file works"         kubectl --kubeconfig "$KC" get pods -n $NS
  expect_output "one RoleBinding"        "1" sh -c "kubectl -n $NS get rolebinding -o name | grep -c '/student$'"
}

test_pod_quota() {
  section "at most 15 Pods per team"
  expect_no     "none before access"     kubectl -n $SCRATCH get resourcequota team-pods
  expect_output "quota of 15 Pods"       "15" kubectl -n $NS get resourcequota team-pods -o jsonpath='{.spec.hard.pods}'
  expect_no     "student can't delete"   kubectl --kubeconfig "$KC" auth can-i delete resourcequotas -n $NS
  expect_no     "student can't change"   kubectl --kubeconfig "$KC" auth can-i patch resourcequotas -n $NS
  # As the student: a Deployment asking for 30 Pods gets only up to the limit.
  kubectl --kubeconfig "$KC" -n $NS apply -f - >/dev/null 2>&1 <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata: {name: quota-test, labels: {app: quota-test}}
spec:
  replicas: 30
  selector: {matchLabels: {app: quota-test}}
  template:
    metadata: {labels: {app: quota-test}}
    spec:
      terminationGracePeriodSeconds: 0
      containers:
        - name: c
          image: europe-west3-docker.pkg.dev/k8s-workshop-11-12-2026/workshop/campus-feedback:v1
          imagePullPolicy: IfNotPresent
          command: ["sleep", "3600"]
          resources: {requests: {cpu: 1m, memory: 8Mi}}
EOF
  local i
  for i in $(seq 1 30); do
    kubectl -n $NS get events --field-selector reason=FailedCreate 2>/dev/null | grep -q 'exceeded quota' && break
    sleep 1
  done
  expect_output "extra Pods refused"     "exceeded quota" kubectl -n $NS get events --field-selector reason=FailedCreate
  expect_output "used stops at 15"       "15" kubectl -n $NS get resourcequota team-pods -o jsonpath='{.status.used.pods}'
  kubectl -n $NS delete deployment quota-test --ignore-not-found >/dev/null
  kubectl -n $NS wait --for=delete pod -l app=quota-test --timeout=60s >/dev/null 2>&1
}

test_short_token_expires() {
  section "token expiry (SLOW)"
  expect_yes    "10m file works"         kubectl --kubeconfig access/$SCRATCH.kubeconfig get pods -n $SCRATCH
  echo "  waiting 11 minutes for the token to expire ..."
  sleep 660
  expect_output "expired is rejected"    "Unauthorized" kubectl --kubeconfig access/$SCRATCH.kubeconfig get pods -n $SCRATCH
}

test_revoke() {
  section "revoke"
  local copy; copy="$(mktemp)"
  ./scripts/make-team-access.sh $SCRATCH --duration 1h >/dev/null
  cp access/$SCRATCH.kubeconfig "$copy"
  expect_yes    "works before revoke"    kubectl --kubeconfig "$copy" get pods -n $SCRATCH
  expect_yes    "revoke succeeds"        ./scripts/make-team-access.sh $SCRATCH --revoke
  expect_no     "file removed"           test -e access/$SCRATCH.kubeconfig
  expect_no     "ServiceAccount gone"    kubectl -n $SCRATCH get serviceaccount student
  expect_no     "binding gone"           kubectl get clusterrolebinding student-node-reader-$SCRATCH
  expect_no     "lease binding gone"     kubectl -n kube-node-lease get rolebinding student-$SCRATCH
  expect_no     "old copy has no access" kubectl --kubeconfig "$copy" get pods -n $SCRATCH
  expect_no     "old copy can't list"    kubectl --kubeconfig "$copy" auth can-i list pods -n $SCRATCH
  rm -f "$copy"
}

test_files_not_tracked() {
  section "git"
  expect_yes    "access/ ignored"        git check-ignore -q access/$NS.kubeconfig
  expect_yes    "backups/ ignored"       git check-ignore -q backups/x.sql
}

kubectl create namespace $SCRATCH >/dev/null 2>&1 || true
test_missing_namespace_fails_cleanly
test_creates_working_file
test_kubeconfig_is_self_contained
test_wrong_identity_reports_real_error
test_psa_label_set
test_privileged_pod_rejected
test_service_types_limited
test_postgres_admitted_under_baseline
test_refresh_is_idempotent
test_pod_quota
if [ "${SLOW:-0}" = 1 ]; then
  ./scripts/make-team-access.sh $SCRATCH --duration 10m >/dev/null
  test_short_token_expires
fi
test_revoke
test_files_not_tracked
kubectl delete namespace $SCRATCH --wait=false >/dev/null 2>&1
done_ok
