#!/bin/sh
# Applies every migration to an empty throwaway Postgres (16+) and tests the
# bank and number rules. Never point it at the live project.
# Usage: PGHOST=... PGPORT=... PGUSER=postgres sh tests/db/run.sh
set -e
case "$PGHOST" in *supabase*) echo "refusing to run against Supabase" >&2; exit 1;; esac
cd "$(dirname "$0")/../.."
db=invoice_checks_test
dropdb --if-exists "$db"; createdb "$db"
run() { psql -X -q -v ON_ERROR_STOP=1 -d "$db" -f "$1"; }
run tests/db/setup.sql
for f in supabase/migrations/*.sql; do run "$f"; done
run tests/db/checks.sql
dropdb "$db"
