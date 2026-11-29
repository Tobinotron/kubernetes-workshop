#!/usr/bin/env bash
# Checks Lab 5 end to end: the student applies the database NetworkPolicy, the API
# keeps working, unrelated and cross-namespace connections are blocked; then the two
# instructor demos (viewer, deployer). team-01 = the pair (student access file),
# team-02 = plays the instructor namespace (admin).
#   ./scripts/make-team-access.sh team-01 && bash tests/test-lab5.sh   (about 1 minute)
set -u
. "$(dirname "$0")/lib.sh"
cd "$REPO"
STUDENT_KC="$REPO/access/team-01.kubeconfig"
INSTR=team-02
st() { kubectl --kubeconfig "$STUDENT_KC" -n team-01 "$@"; }
cli() { st exec deploy/client -- python cli.py "$@"; }

teardown() {
  kubectl -n team-01 delete networkpolicy db-allow-api --ignore-not-found >/dev/null
  kubectl -n $INSTR delete networkpolicy db-allow-api --ignore-not-found >/dev/null
  kubectl -n $INSTR delete deployment secret-reader --ignore-not-found >/dev/null
  kubectl -n $INSTR wait --for=delete pod -l app=secret-reader --timeout=60s >/dev/null 2>&1
  kubectl -n $INSTR delete -f k8s/lab5/demo/viewer.yaml -f k8s/lab5/demo/deployer.yaml --ignore-not-found >/dev/null 2>&1
}
trap teardown EXIT
[ -s "$STUDENT_KC" ] || { echo "  run ./scripts/make-team-access.sh team-01 first"; exit 1; }
teardown

section "before the policy"
expect_output "client -> own DB open"    "OPEN" cli tcp postgres 5432
expect_output "client -> other DB open"  "OPEN" cli tcp postgres.$INSTR 5432
expect_yes    "API works"                cli list

section "student applies the policy"
expect_yes    "apply as student"         st apply -f k8s/lab5/db-networkpolicy.yaml
expect_output "policy listed"            "db-allow-api" st get networkpolicy

section "after the policy"
expect_output "client -> own DB blocked" "timed out" cli tcp postgres 5432
expect_yes    "API still works"          cli list
expect_no     "no failed reads"          sh -c "kubectl --kubeconfig '$STUDENT_KC' -n team-01 exec deploy/client -- timeout 8 python cli.py watch /api/feedback 2>&1 | grep -E ' (5[0-9][0-9]|URLError|RemoteDisconnected) '"
expect_output "reads return 200"         " 200 " st exec deploy/client -- timeout 4 python cli.py watch /api/feedback
expect_output "other DB still open"      "OPEN" cli tcp postgres.$INSTR 5432

section "instructor applies the policy on cue"
expect_yes    "apply in instructor ns"   kubectl -n $INSTR apply -f k8s/lab5/db-networkpolicy.yaml
expect_output "other DB now blocked"     "timed out" cli tcp postgres.$INSTR 5432
expect_yes    "instructor API works"     kubectl -n $INSTR exec deploy/client -- python cli.py list

section "demo: viewer"
VIEWER="--as=system:serviceaccount:$INSTR:viewer"
expect_yes    "apply viewer"             kubectl -n $INSTR apply -f k8s/lab5/demo/viewer.yaml
expect_yes    "viewer lists pods"        kubectl auth can-i list pods -n $INSTR $VIEWER
expect_no     "viewer reads secrets"     kubectl auth can-i get secrets -n $INSTR $VIEWER
expect_output "real get is Forbidden"    "Forbidden" kubectl get secrets -n $INSTR $VIEWER
expect_yes    "real pod list works"      kubectl get pods -n $INSTR $VIEWER

section "demo: deployer"
DEPLOYER="--as=system:serviceaccount:$INSTR:deployer"
expect_yes    "apply deployer"           kubectl -n $INSTR apply -f k8s/lab5/demo/deployer.yaml
expect_no     "deployer reads secrets"   kubectl auth can-i get secrets -n $INSTR $DEPLOYER
expect_output "direct read Forbidden"    "Forbidden" kubectl get secret db-credentials -n $INSTR $DEPLOYER
expect_yes    "deployer creates it"      kubectl -n $INSTR apply -f k8s/lab5/demo/secret-reader-deployment.yaml $DEPLOYER
expect_yes    "secret-reader ready"      kubectl -n $INSTR rollout status deployment/secret-reader --timeout=60s $DEPLOYER
INSTR_PW="$(kubectl -n $INSTR get secret db-credentials -o jsonpath='{.data.POSTGRES_PASSWORD}' | base64 -d)"
expect_output "password in the log"      "database password: $INSTR_PW" kubectl -n $INSTR logs deployment/secret-reader $DEPLOYER

done_ok
