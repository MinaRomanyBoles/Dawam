#!/usr/bin/env bash
# Verifies both:
#   1. Clean migration replay from 001..latest on an isolated empty database.
#   2. Upgrade from the reviewed 030 baseline (with an existing legacy punch row
#      lacking branch_name) through 031+ forward migrations.
# Never modifies or resets the working `postgres` database.
set -euo pipefail

CONTAINER="${DAWAM_PG_CONTAINER:-supabase_db_dawam_app}"
MIGRATIONS_DIR="${DAWAM_MIGRATIONS_DIR:-supabase/migrations}"
SUFFIX="$(date -u +%s)_$$"
CLEAN_DB="dawam_mig_clean_${SUFFIX}"
UPGRADE_DB="dawam_mig_upg_${SUFFIX}"

psql_exec() {
  local db="$1"
  shift
  docker exec -i "${CONTAINER}" psql -U supabase_admin -d "${db}" -v ON_ERROR_STOP=1 "$@"
}

cleanup() {
  for db in "${CLEAN_DB}" "${UPGRADE_DB}"; do
    docker exec -i "${CONTAINER}" psql -U supabase_admin -d postgres -c \
      "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname = '${db}' AND pid <> pg_backend_pid(); DROP DATABASE IF EXISTS ${db};" >/dev/null 2>&1 || true
  done
}
trap cleanup EXIT

prepare_db() {
  local db="$1"
  psql_exec postgres -c "CREATE DATABASE ${db} TEMPLATE template0;" >/dev/null
  # Replicate Supabase auth schema stub + extensions needed by Dawam migrations.
  psql_exec "${db}" <<'SQL' >/dev/null
CREATE SCHEMA IF NOT EXISTS auth;
CREATE SCHEMA IF NOT EXISTS extensions;
CREATE TABLE IF NOT EXISTS auth.users (
  id uuid PRIMARY KEY,
  email text
);
CREATE OR REPLACE FUNCTION auth.uid()
RETURNS uuid
LANGUAGE sql
STABLE
AS $$
  SELECT nullif(current_setting('request.jwt.claim.sub', true), '')::uuid;
$$;
GRANT USAGE ON SCHEMA auth TO postgres, anon, authenticated, service_role;
GRANT SELECT ON auth.users TO postgres, service_role;
GRANT USAGE ON SCHEMA extensions TO postgres, anon, authenticated, service_role;
SQL
}

apply_migration_file() {
  local db="$1"
  local file="$2"
  # Ignore pg_cron scheduling statement when running inside an isolated scratch DB
  # where pg_cron is only installed in the primary postgres database.
  if grep -q "cron.schedule" "${file}"; then
    sed 's/^SELECT cron\.schedule/-- skipped in scratch db: SELECT cron.schedule/' "${file}" | psql_exec "${db}" >/dev/null
  else
    psql_exec "${db}" < "${file}" >/dev/null
  fi
}

echo "=== 1. Clean migration replay (001..latest) on ${CLEAN_DB} ==="
prepare_db "${CLEAN_DB}"
COUNT_CLEAN=0
for f in "${MIGRATIONS_DIR}"/*.sql; do
  apply_migration_file "${CLEAN_DB}" "${f}"
  COUNT_CLEAN=$((COUNT_CLEAN + 1))
done
CLEAN_CHECK="$(psql_exec "${CLEAN_DB}" -t -A -c "
SELECT (SELECT count(*) FROM information_schema.columns WHERE table_schema='public' AND table_name='punches' AND column_name='branch_name')::text
  || '|' || (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='private' AND p.proname='build_punch_receipt')::text;
")"
if [[ "${CLEAN_CHECK}" != "1|1" ]]; then
  echo "Clean migration check failed: ${CLEAN_CHECK}" >&2
  exit 1
fi
echo "CLEAN_REPLAY_OK migrations=${COUNT_CLEAN}"

echo "=== 2. Upgrade replay (001..030 -> seed legacy punch -> 031+) on ${UPGRADE_DB} ==="
prepare_db "${UPGRADE_DB}"
for f in "${MIGRATIONS_DIR}"/*.sql; do
  base="$(basename "${f}")"
  if [[ "${base}" > "202612240030_closed_month_guard.sql" ]]; then
    continue
  fi
  apply_migration_file "${UPGRADE_DB}" "${f}"
done

# Seed a legacy pre-031 punch row (before branch_name column existed).
psql_exec "${UPGRADE_DB}" <<'SQL' >/dev/null
INSERT INTO auth.users (id, email) VALUES ('11111111-1111-1111-1111-111111111111', 'upg@example.test');
INSERT INTO public.companies (id, owner_id, name) VALUES ('22222222-2222-2222-2222-222222222222', '11111111-1111-1111-1111-111111111111', 'Upgrade Co');
INSERT INTO public.branches (company_id, id, name) VALUES ('22222222-2222-2222-2222-222222222222', '33333333-3333-3333-3333-333333333333', 'Legacy Maadi');
INSERT INTO public.employees (company_id, id, employee_code, name) VALUES ('22222222-2222-2222-2222-222222222222', '44444444-4444-4444-4444-444444444444', '900001', 'Legacy Emp');
INSERT INTO public.assignments (company_id, id, employee_id, branch_id, active_dates, entry_reason)
VALUES ('22222222-2222-2222-2222-222222222222', '88888888-8888-8888-8888-888888888888', '44444444-4444-4444-4444-444444444444', '33333333-3333-3333-3333-333333333333', daterange('2026-01-01', NULL, '[)'), 'hire');
INSERT INTO public.shift_instances (company_id, id, employee_id, branch_id, assignment_id, workday, day_kind, starts_at, ends_at)
VALUES ('22222222-2222-2222-2222-222222222222', '99999999-9999-9999-9999-999999999999', '44444444-4444-4444-4444-444444444444', '33333333-3333-3333-3333-333333333333', '88888888-8888-8888-8888-888888888888', '2026-03-10', 'work', '2026-03-10 09:00:00+02', '2026-03-10 17:00:00+02');
INSERT INTO public.punch_attempts (company_id, id, request_id, employee_id, branch_id, action, result, credential_version)
VALUES ('22222222-2222-2222-2222-222222222222', '55555555-5555-5555-5555-555555555555', '66666666-6666-6666-6666-666666666666', '44444444-4444-4444-4444-444444444444', '33333333-3333-3333-3333-333333333333', 'IN', 'accepted', 1);
INSERT INTO public.punches (company_id, id, employee_id, branch_id, assignment_id, shift_id, attempt_id, action, occurred_at, source)
VALUES ('22222222-2222-2222-2222-222222222222', '77777777-7777-7777-7777-777777777777', '44444444-4444-4444-4444-444444444444', '33333333-3333-3333-3333-333333333333', '88888888-8888-8888-8888-888888888888', '99999999-9999-9999-9999-999999999999', '55555555-5555-5555-5555-555555555555', 'IN', '2026-03-10 09:05:00+02', 'self');
SQL

# Apply forward migrations > 030.
COUNT_FWD=0
for f in "${MIGRATIONS_DIR}"/*.sql; do
  base="$(basename "${f}")"
  if [[ ! "${base}" > "202612240030_closed_month_guard.sql" ]]; then
    continue
  fi
  apply_migration_file "${UPGRADE_DB}" "${f}"
  COUNT_FWD=$((COUNT_FWD + 1))
done

# Verify backfill AND immutability after branch rename.
BACKFILLED="$(psql_exec "${UPGRADE_DB}" -q -t -A -c "
UPDATE public.branches SET name = 'Renamed Branch' WHERE id = '33333333-3333-3333-3333-333333333333';
SELECT branch_name FROM public.punches WHERE id = '77777777-7777-7777-7777-777777777777';
")"
if [[ "${BACKFILLED}" != "Legacy Maadi" ]]; then
  echo "Upgrade backfill failed: expected 'Legacy Maadi', got '${BACKFILLED}'" >&2
  exit 1
fi

echo "UPGRADE_FROM_030_OK forward_migrations=${COUNT_FWD} backfilled_branch=${BACKFILLED}"
