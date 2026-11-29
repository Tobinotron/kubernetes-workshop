#!/usr/bin/env bash
# Replays every kubectl command from the Lab 1-4 handouts (plus the extra commands the
# guides use), in order, AS THE STUDENT (access/team-01.kubeconfig). Fails on the
# first "Forbidden": that means the student Role is missing a permission.
# Long-running commands are bounded (watches time out, logs use --tail, the stuck v3
# rollout uses a short timeout). Instructor-only demos (OOM, Pending Pod, PV) are skipped.
#   ./scripts/make-team-access.sh team-01 && bash tests/replay-labs-1-4.sh   (about 4 minutes)
set -u
. "$(dirname "$0")/lib.sh"
cd "$REPO"
export NS=team-01
LOG="$REPO/.superpowers/replay.log"
mkdir -p "$(dirname "$LOG")"; : > "$LOG"
COUNT=0

# run [--any-exit] <command…>: must not be forbidden; must exit 0 unless --any-exit.
run() {
  local any=false
  [ "$1" = --any-exit ] && { any=true; shift; }
  local out rc
  out="$("$@" 2>&1)"; rc=$?
  COUNT=$((COUNT + 1))
  printf '\n$ %s\n%s\n' "$*" "$out" >> "$LOG"
  if printf '%s' "$out" | grep -qE 'Error from server \(Forbidden\)|is forbidden: User'; then
    printf '  FAIL  forbidden: %s\n        %s\n' "$*" "$(printf '%s' "$out" | grep -E 'Forbidden|forbidden: User' | head -2)"
    exit 1
  fi
  if [ "$any" = false ] && [ $rc -ne 0 ]; then
    printf '  FAIL  exit %d: %s\n        %s\n' "$rc" "$*" "$(printf '%s' "$out" | tail -2)"
    exit 1
  fi
}
k() { run kubectl -n "$NS" "$@"; }
k_any() { run --any-exit kubectl -n "$NS" "$@"; }
# A Running API Pod that is not shutting down (the handout's "not Terminating" advice).
first_api_pod() {
  kubectl -n "$NS" get pods -l app=api -o json \
    | jq -r '[.items[] | select(.metadata.deletionTimestamp == null and .status.phase == "Running")][0].metadata.name'
}

section "reset (admin)"
[ -s access/$NS.kubeconfig ] || { echo "  run ./scripts/make-team-access.sh $NS first"; exit 1; }
./scripts/reset-workshop.sh >/dev/null
export KUBECONFIG="$REPO/access/$NS.kubeconfig"
trap 'git -C "$REPO" restore k8s/' EXIT
echo "  as: $(kubectl auth whoami -o jsonpath='{.status.userInfo.username}' 2>/dev/null || echo student)"

section "Lab 1"
k auth can-i list pods
k get pods
k apply -f k8s/lab1/api.yaml
k get deploy,rs,pods,svc -o wide
k get pods -l app=api -o 'custom-columns=POD:.metadata.name,OWNER-KIND:.metadata.ownerReferences[0].kind,OWNER:.metadata.ownerReferences[0].name'
k get rs -l app=api -o 'custom-columns=RS:.metadata.name,OWNER:.metadata.ownerReferences[0].name'
k describe svc api
k get pods --show-labels
k get endpointslices -l kubernetes.io/service-name=api
k_any get pods -l app=api -o wide -w --output-watch-events --request-timeout=3s
k apply -f k8s/lab1/client.yaml
k rollout status deployment/client --timeout=60s
k rollout status deployment/api --timeout=60s
k logs deploy/client --tail=5
k get pods -l app=api -o 'custom-columns=NAME:.metadata.name,UID:.metadata.uid,NODE:.spec.nodeName,IP:.status.podIP'
k delete pod "$(first_api_pod)"
k get endpointslices -l kubernetes.io/service-name=api
k get events --sort-by=.lastTimestamp
sed -i '' 's/replicas: 2 #/replicas: 3 #/' k8s/lab1/api.yaml
k_any diff -f k8s/lab1/api.yaml
k apply -f k8s/lab1/api.yaml
k get rs,pods -l app=api
k delete pod "$(first_api_pod)"
k rollout status deployment/api --timeout=60s
kubectl -n "$NS" port-forward svc/api 18080:80 >> "$LOG" 2>&1 &
PF=$!
for _ in $(seq 1 20); do curl -s -m 1 localhost:18080/api/info >/dev/null && break; sleep 0.5; done
run curl -s -m 2 localhost:18080/api/info
kill $PF 2>/dev/null
echo "  ok    $COUNT commands"

section "Lab 2"
k logs deploy/client --tail=5
k_any diff -f k8s/lab2/api.yaml
k apply -f k8s/lab2/api.yaml
k rollout status deployment/api --timeout=90s
k get rs -l app=api
k get pods -l app=api
POD="$(first_api_pod)"
k exec "$POD" -- touch /tmp/fail-readiness
k wait --for=condition=Ready=false "pod/$POD" --timeout=30s
k get pods -l app=api
k get endpointslices -l kubernetes.io/service-name=api -o 'jsonpath={range .items[*].endpoints[*]}{.targetRef.name} ready={.conditions.ready}{"\n"}{end}'
k exec "$POD" -- rm /tmp/fail-readiness
k get pod "$POD" -o 'jsonpath={.metadata.uid} restarts={.status.containerStatuses[0].restartCount}{"\n"}'
k exec "$POD" -- touch /tmp/fail-liveness
k wait --for=jsonpath='{.status.containerStatuses[0].restartCount}'=1 "pod/$POD" --timeout=90s
k wait --for=condition=Ready "pod/$POD" --timeout=60s
k get pod "$POD" -o 'jsonpath={.metadata.uid} restarts={.status.containerStatuses[0].restartCount}{"\n"}'
k describe pod "$POD"
sed -i '' 's/image: campus-feedback:v1 #/image: campus-feedback:v2 #/; s/change-cause: "v1 with probes"/change-cause: "v2 release"/' k8s/lab2/api.yaml
k_any diff -f k8s/lab2/api.yaml
k apply -f k8s/lab2/api.yaml
k rollout status deployment/api --timeout=90s
k rollout history deployment/api
sed -i '' 's/image: campus-feedback:v2 #/image: campus-feedback:v3 #/; s/change-cause: "v2 release"/change-cause: "v3 release"/' k8s/lab2/api.yaml
k apply -f k8s/lab2/api.yaml
k_any rollout status deployment/api --timeout=15s
k get pods -l app=api
NEW="$(kubectl -n "$NS" get pods -l app=api -o jsonpath='{range .items[?(@.status.containerStatuses[0].ready==false)]}{.metadata.name}{end}')"
k describe pod "$NEW"
k logs "$NEW"
k get deploy api -o 'jsonpath={range .status.conditions[*]}{.type}={.status} {.reason}{"\n"}{end}'
k rollout undo deployment/api
k rollout status deployment/api --timeout=90s
k rollout history deployment/api
sed -i '' 's/image: campus-feedback:v3 #/image: campus-feedback:v2 #/; s/change-cause: "v3 release"/change-cause: "v2 release"/' k8s/lab2/api.yaml
k diff -f k8s/lab2/api.yaml
echo "  ok    $COUNT commands"

section "Lab 3"
k apply -f k8s/lab3/api.yaml
k rollout status deployment/api --timeout=90s
k get deploy client
k get deploy api -o 'jsonpath={.spec.template.spec.containers[0].resources}{"\n"}'
k_any top pods
k get pods -l app=api -o 'custom-columns=NAME:.metadata.name,RESTARTS:.status.containerStatuses[0].restartCount,LAST:.status.containerStatuses[0].lastState.terminated.reason'
k apply -f k8s/lab3/hpa.yaml
k get hpa api
k describe hpa api
k_any get hpa api -w --request-timeout=3s
k apply -f k8s/lab3/loadgen.yaml
k wait --for=condition=Ready pod -l app=loadgen --timeout=60s
k logs job/loadgen --tail=5
k_any top pods -l app=api
run --any-exit kubectl top nodes
run kubectl get nodes
run kubectl describe nodes
k get job loadgen
k delete job loadgen
k delete job loadgen --ignore-not-found
k delete hpa api
k apply -f k8s/lab3/api.yaml
k get deploy api
echo "  ok    $COUNT commands"

section "Lab 4"
k delete hpa api --ignore-not-found
k apply -f k8s/lab4/configmap.yaml -f k8s/lab4/api.yaml
k rollout status deployment/api --timeout=90s
k exec deploy/client -- python cli.py info
k get configmap app-config -o yaml
k get secret db-credentials -o yaml
run sh -c "kubectl -n $NS get secret db-credentials -o 'jsonpath={.data.POSTGRES_PASSWORD}' | base64 -d"
sed -i '' 's/BANNER: "Welcome to Campus Feedback"/BANNER: "Hello from the replay"/' k8s/lab4/configmap.yaml
k apply -f k8s/lab4/configmap.yaml
k get configmap app-config -o jsonpath='{.data.BANNER}{"\n"}'
k exec deploy/client -- python cli.py info
k exec deploy/api -- printenv BANNER
k rollout restart deployment/api
k rollout status deployment/api --timeout=90s
k get deploy api -o jsonpath='{.spec.template.metadata.annotations}{"\n"}'
k exec deploy/client -- python cli.py add "Replay: first record"
k exec deploy/client -- python cli.py add "Replay: second record"
k exec deploy/client -- python cli.py list
k get statefulset,pod,pvc -l app=postgres
k get pvc
k get pvc data-postgres-0 -o 'jsonpath={.metadata.uid} {.spec.volumeName}{"\n"}'
k get pod postgres-0 -o 'jsonpath={.metadata.uid}{"\n"}'
k_any get pods -o wide -w --output-watch-events --request-timeout=3s
k_any exec deploy/client -- timeout 5 python cli.py watch /api/feedback
k delete pod postgres-0
k wait --for=condition=Ready pod/postgres-0 --timeout=120s
k exec deploy/client -- python cli.py list
k logs postgres-0
k get pods -l app=api
echo "  ok    $COUNT commands"

echo
echo "REPLAY OK ($COUNT commands as the student, log: .superpowers/replay.log)"
