#!/usr/bin/env bash
# Back up each team's feedback database (instructor, admin access). Run it before the
# workshop, after the databases are pre-deployed, and optionally in the breaks.
#
#   ./scripts/backup-db.sh team-01 team-02 ...
#
# Writes backups/<namespace>-<YYYYMMDD-HHMMSS>.sql (git-ignored). Restore with
# scripts/restore-db.sh. The dump drops and re-creates the tables when restored, so
# a restore replaces the current data instead of adding to it.
set -euo pipefail
cd "$(dirname "$0")/.."

[ $# -gt 0 ] || { sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'; exit 2; }

mkdir -p backups
for ns in "$@"; do
  file="backups/$ns-$(date +%Y%m%d-%H%M%S).sql"
  kubectl -n "$ns" exec postgres-0 -- sh -c \
    'pg_dump --clean --if-exists --no-owner -U "$POSTGRES_USER" -d "$POSTGRES_DB"' > "$file.tmp"
  mv "$file.tmp" "$file"
  echo "$ns: $file ($(grep -c '' "$file") lines)"
done
