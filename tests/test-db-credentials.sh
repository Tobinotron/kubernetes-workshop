#!/usr/bin/env bash
# Checks scripts/deploy-db.sh: every team database gets its own random password, so no
# pair can log in to another team's database, even from inside its own postgres-0.
# Migrates databases that still use the old shared password. team-01 = a pair
# (student access file), team-02 = instructor namespace, db-test = a fresh namespace.
#   ./scripts/make-team-access.sh team-01 && bash tests/test-db-credentials.sh   (about 2 minutes)
set -u
. "$(dirname "$0")/lib.sh"
cd "$REPO"
OLD=workshop-only-not-secret
KC="$REPO/access/team-01.kubeconfig"
FRESH=db-test
pw() { kubectl -n "$1" get secret db-credentials -o jsonpath='{.data.POSTGRES_PASSWORD}' | base64 -d; }
[ -s "$KC" ] || { echo "  run ./scripts/make-team-access.sh team-01 first"; exit 1; }

section "existing databases are migrated"
expect_yes    "deploy-db succeeds"       ./scripts/deploy-db.sh team-01 team-02
P1="$(pw team-01)"; P2="$(pw team-02)"
expect_no     "team-01 not shared pw"    test "$P1" = "$OLD"
expect_no     "team-02 not shared pw"    test "$P2" = "$OLD"
expect_no     "passwords differ"         test "$P1" = "$P2"
expect_yes    "long enough (>=20)"       test "${#P1}" -ge 20
expect_yes    "team-01 app works"        kubectl --kubeconfig "$KC" -n team-01 exec deploy/client -- python cli.py list
expect_yes    "team-02 app works"        kubectl -n team-02 exec deploy/client -- python cli.py list

section "cross-team login refused"
expect_output "own pw on team-02 fails"  "password authentication failed" \
  kubectl --kubeconfig "$KC" -n team-01 exec postgres-0 -- sh -c \
  'PGPASSWORD=$POSTGRES_PASSWORD psql -h postgres.team-02 -U feedback -d feedback -tc "select 1"'
expect_output "old pw on team-02 fails"  "password authentication failed" \
  kubectl --kubeconfig "$KC" -n team-01 exec postgres-0 -- sh -c \
  "PGPASSWORD=$OLD psql -h postgres.team-02 -U feedback -d feedback -tc 'select 1'"
expect_output "own pw on own db works"   "1" \
  kubectl --kubeconfig "$KC" -n team-01 exec postgres-0 -- sh -c \
  'PGPASSWORD=$POSTGRES_PASSWORD psql -h postgres -U feedback -d feedback -tc "select 1"'

section "second run changes nothing"
expect_yes    "deploy-db again"          ./scripts/deploy-db.sh team-01
expect_yes    "same password"            test "$(pw team-01)" = "$P1"

section "fresh namespace"
kubectl delete namespace $FRESH --ignore-not-found --wait=true >/dev/null 2>&1
kubectl create namespace $FRESH >/dev/null
expect_yes    "deploy into new ns"       ./scripts/deploy-db.sh $FRESH
expect_no     "fresh not shared pw"      test "$(pw $FRESH)" = "$OLD"
expect_output "fresh db accepts it"      "1" kubectl -n $FRESH exec postgres-0 -- sh -c \
  'PGPASSWORD=$POSTGRES_PASSWORD psql -h postgres -U feedback -d feedback -tc "select 1"'
expect_output "Lab 4 annotation moment"  "POSTGRES_PASSWORD" \
  kubectl -n $FRESH get secret db-credentials -o jsonpath='{.metadata.annotations.kubectl\.kubernetes\.io/last-applied-configuration}'
expect_no     "no password in Git"       grep -rq "$OLD" k8s/
kubectl delete namespace $FRESH --wait=false >/dev/null

done_ok
