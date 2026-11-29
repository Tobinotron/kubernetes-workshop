#!/usr/bin/env bash
# Return a team namespace to the start of Lab 1: remove everything the labs (1-5)
# create, keep the database and its PersistentVolumeClaim (and so the records).
#   NS=team-01 ./scripts/reset-lab.sh
set -euo pipefail
NS="${NS:?set NS, e.g. export NS=team-01}"
kubectl -n "$NS" delete hpa api --ignore-not-found
kubectl -n "$NS" delete job loadgen --ignore-not-found
kubectl -n "$NS" delete pod too-big --ignore-not-found
kubectl -n "$NS" delete deployment api client --ignore-not-found
kubectl -n "$NS" delete service api --ignore-not-found
kubectl -n "$NS" delete configmap app-config --ignore-not-found
kubectl -n "$NS" delete networkpolicy db-allow-api --ignore-not-found
kubectl -n "$NS" get all,pvc
