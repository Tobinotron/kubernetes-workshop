#!/usr/bin/env bash
# Deploy (or update) the feedback database in team namespaces, each with its OWN random
# password (instructor, admin access). Safe to run again: an existing password is kept.
#
#   ./scripts/deploy-db.sh team-01 team-02 ...
#
# - No Secret yet: creates "db-credentials" with a random 24-character password.
# - Secret still has the old shared workshop password: changes it in PostgreSQL,
#   updates the Secret, and restarts postgres-0 and the API so they use the new one.
# - Then applies k8s/db/postgres.yaml and waits until postgres-0 is ready.
#
# The Secret is applied from plain text (stringData), so Lab 4 can show how
# "kubectl apply" leaves the value readable in an annotation.
set -euo pipefail
cd "$(dirname "$0")/.."

OLD_SHARED=workshop-only-not-secret
[ $# -gt 0 ] || { sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'; exit 2; }

for ns in "$@"; do
  if ! err="$(kubectl get namespace "$ns" 2>&1 >/dev/null)"; then
    echo "$ns: $err" >&2; exit 1
  fi
done

new_password() { head -c 64 /dev/urandom | base64 | LC_ALL=C tr -dc 'A-Za-z0-9' | cut -c1-24; }

apply_secret() {
  kubectl -n "$1" apply -f - >/dev/null <<EOF
apiVersion: v1
kind: Secret
metadata:
  name: db-credentials
  labels:
    app: postgres
type: Opaque
stringData:
  POSTGRES_DB: feedback
  POSTGRES_USER: feedback
  POSTGRES_PASSWORD: $2
EOF
}

wait_postgres() {
  for _ in $(seq 1 60); do kubectl -n "$1" get pod postgres-0 >/dev/null 2>&1 && break; sleep 1; done
  kubectl -n "$1" wait --for=condition=Ready pod/postgres-0 --timeout=180s >/dev/null
}

for ns in "$@"; do
  current="$(kubectl -n "$ns" get secret db-credentials -o jsonpath='{.data.POSTGRES_PASSWORD}' 2>/dev/null | base64 -d || true)"
  if [ -z "$current" ]; then
    apply_secret "$ns" "$(new_password)"
    echo "$ns: created db-credentials with a random password"
  elif [ "$current" = "$OLD_SHARED" ]; then
    pw="$(new_password)"
    if kubectl -n "$ns" get pod postgres-0 >/dev/null 2>&1; then
      kubectl -n "$ns" exec postgres-0 -- sh -c \
        "psql -q -U \"\$POSTGRES_USER\" -d \"\$POSTGRES_DB\" -c \"ALTER USER \\\"\$POSTGRES_USER\\\" PASSWORD '$pw'\""
    fi
    apply_secret "$ns" "$pw"
    if kubectl -n "$ns" get pod postgres-0 >/dev/null 2>&1; then
      kubectl -n "$ns" delete pod postgres-0 >/dev/null
    fi
    echo "$ns: replaced the shared password with a random one"
    ROTATED=1
  else
    echo "$ns: keeps its existing password"
  fi

  kubectl -n "$ns" apply -f k8s/db/postgres.yaml >/dev/null
  wait_postgres "$ns"

  if [ "${ROTATED:-0}" = 1 ] && kubectl -n "$ns" get deployment api >/dev/null 2>&1; then
    kubectl -n "$ns" rollout restart deployment/api >/dev/null
    kubectl -n "$ns" rollout status deployment/api --timeout=120s >/dev/null
    echo "$ns: restarted the API (it reads the password at start)"
  fi
  ROTATED=0
  echo "$ns: database ready"
done
