#!/usr/bin/env bash
# Checks scripts/backup-db.sh and scripts/restore-db.sh on team-02 (team-01's data is
# never touched): backup, restore into a running database, restore after the data is
# destroyed.
#   bash tests/test-backup-restore.sh
set -u
. "$(dirname "$0")/lib.sh"
cd "$REPO"
NS=team-02
MARKER="restore-marker-$RANDOM$RANDOM"

cli() { kubectl -n $NS exec deploy/client -- python cli.py "$@"; }
count() { cli list | sed -n 's/^(\([0-9]*\) records.*/\1/p'; }
marker_count() { cli list | grep -c "$MARKER"; }

if ! kubectl -n $NS get deploy/client deploy/api statefulset/postgres >/dev/null 2>&1; then
  echo "team-02 needs Postgres, the API and the client. Prepare it with:"
  echo "  kubectl create namespace team-02 && kubectl -n team-02 apply -f k8s/db/postgres.yaml"
  echo "  kubectl -n team-02 apply -f k8s/lab4/configmap.yaml -f k8s/lab4/api.yaml -f k8s/lab1/client.yaml"
  exit 1
fi

section "backup"
cli add "$MARKER" >/dev/null
BEFORE="$(count)"
OUT="$(./scripts/backup-db.sh $NS 2>&1)"; echo "$OUT" | sed 's/^/        /'
DUMP="$(echo "$OUT" | grep -o "backups/$NS-[0-9-]*\.sql" | tail -1)"
expect_yes    "dump file written"      test -s "$DUMP"
expect_yes    "dump has the marker"    grep -q "$MARKER" "$DUMP"

section "restore into running database"
kubectl -n $NS exec postgres-0 -- sh -c 'psql -q -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "DELETE FROM feedback"' >/dev/null
expect_output "rows deleted"           "(0 records" cli list
expect_yes    "restore succeeds"       ./scripts/restore-db.sh $NS "$DUMP"
expect_yes    "marker exactly once"    sh -c '[ "$1" = 1 ]' _ "$(marker_count)"
expect_yes    "same count as before"   sh -c '[ "$1" = "$2" ]' _ "$(count)" "$BEFORE"

section "restore after data destroyed"
OLD_PVC="$(kubectl -n $NS get pvc data-postgres-0 -o jsonpath='{.metadata.uid}')"
expect_no     "refuses without --yes"  sh -c "echo n | ./scripts/restore-db.sh $NS '$DUMP' --recreate"
expect_yes    "recreate + restore"     ./scripts/restore-db.sh $NS "$DUMP" --recreate --yes
NEW_PVC="$(kubectl -n $NS get pvc data-postgres-0 -o jsonpath='{.metadata.uid}')"
expect_no     "PVC is new"             test "$OLD_PVC" = "$NEW_PVC"
expect_yes    "postgres-0 Ready"       kubectl -n $NS wait --for=condition=Ready pod/postgres-0 --timeout=60s
expect_yes    "marker back once"       sh -c '[ "$1" = 1 ]' _ "$(marker_count)"
expect_yes    "same count again"       sh -c '[ "$1" = "$2" ]' _ "$(count)" "$BEFORE"

section "git"
expect_yes    "backups/ ignored"       git check-ignore -q "$DUMP"

done_ok
