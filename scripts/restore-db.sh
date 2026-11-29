#!/usr/bin/env bash
# Restore a team's feedback database from a dump made by scripts/backup-db.sh
# (instructor, admin access).
#
#   ./scripts/restore-db.sh team-01 backups/team-01-20261129-120000.sql
#       The database still runs: replace its data with the dump.
#   ./scripts/restore-db.sh team-01 backups/team-01-20261129-120000.sql --recreate [--yes]
#       The data directory was destroyed (Postgres won't start, or the volume was wiped):
#       delete the StatefulSet AND the volume (PVC), re-create the database from
#       k8s/db/postgres.yaml, then restore. Asks first unless --yes is given.
set -euo pipefail
cd "$(dirname "$0")/.."

usage() { sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; exit 2; }
NS="${1:-}"; DUMP="${2:-}"
[ -n "$NS" ] && [ -n "$DUMP" ] || usage
shift 2
RECREATE=false; YES=false
for arg in "$@"; do
  case "$arg" in
    --recreate) RECREATE=true ;;
    --yes) YES=true ;;
    *) echo "unknown option: $arg" >&2; usage ;;
  esac
done
[ -s "$DUMP" ] || { echo "dump file $DUMP not found or empty" >&2; exit 1; }
if ! err="$(kubectl get namespace "$NS" 2>&1 >/dev/null)"; then
  if printf '%s' "$err" | grep -q NotFound; then
    echo "namespace $NS not found (nothing was changed)" >&2
  else
    echo "cannot check namespace $NS (nothing was changed). Run this with admin access. kubectl said:" >&2
    echo "  $err" >&2
  fi
  exit 1
fi

if [ "$RECREATE" = true ]; then
  if [ "$YES" != true ]; then
    printf 'This DELETES the database and its volume in %s, then restores %s. Continue? [y/N] ' "$NS" "$DUMP"
    read -r answer
    [ "$answer" = y ] || [ "$answer" = Y ] || { echo "aborted, nothing changed"; exit 1; }
  fi
  kubectl -n "$NS" delete statefulset postgres --ignore-not-found
  kubectl -n "$NS" wait --for=delete pod/postgres-0 --timeout=120s 2>/dev/null || true
  kubectl -n "$NS" delete pvc data-postgres-0 --ignore-not-found
  kubectl -n "$NS" apply -f k8s/db/postgres.yaml
  # "rollout status" can report done before the new Pod exists, so wait for the Pod itself.
  for _ in $(seq 1 60); do
    kubectl -n "$NS" get pod postgres-0 >/dev/null 2>&1 && break
    sleep 1
  done
  kubectl -n "$NS" wait --for=condition=Ready pod/postgres-0 --timeout=180s
fi

kubectl -n "$NS" exec -i postgres-0 -- sh -c \
  'psql -q -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB"' < "$DUMP"
echo "$NS: restored from $DUMP"
