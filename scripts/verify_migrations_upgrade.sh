#!/usr/bin/env bash
# Verifies:
#   1. Clean migration replay from 001..latest on an isolated empty database.
#   2. Upgrade from the 030 baseline (with legacy punch lacking branch_name and
#      branch/policy lacking verification_radius_m) through 031..032+.
#   3. Upgrade from the 031 baseline (with existing branch/policy lacking
#      verification_radius_m) through 032+.
# Never modifies or resets the working `postgres` database.
set -euo pipefail

CONTAINER="${DAWAM_PG_CONTAINER:-supabase_db_dawam_app}"
MIGRATIONS_DIR="${DAWAM_MIGRATIONS_DIR:-supabase/migrations}"
SUFFIX="$(date -u +%s)_$$"
CLEAN_DB="dawam_mig_clean_${SUFFIX}"
UPGRADE_030_DB="dawam_mig_upg030_${SUFFIX}"
UPGRADE_031_DB="dawam_mig_upg031_${SUFFIX}"

psql_exec() {
  local db="$1"
  shift
  docker exec -i "${CONTAINER}" psql -U supabase_admin -d "${db}" -v ON_ERROR_STOP=1 "$@"
}

cleanup() {
  local main_exit=$?
  local cleanup_err=0
  set +e
  for db in "${CLEAN_DB}" "${UPGRADE_030_DB}" "${UPGRADE_031_DB}"; do
    docker exec -i "${CONTAINER}" psql -U supabase_admin -d postgres -v ON_ERROR_STOP=1 -c \
      "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname = '${db}' AND pid <> pg_backend_pid();" >/dev/null
    if [[ $? -ne 0 ]]; then
      echo "CLEANUP_ERROR: failed to terminate backends for ${db}" >&2
      cleanup_err=1
    fi
    docker exec -i "${CONTAINER}" psql -U supabase_admin -d postgres -v ON_ERROR_STOP=1 -c \
      "DROP DATABASE IF EXISTS \"${db}\";" >/dev/null
    if [[ $? -ne 0 ]]; then
      echo "CLEANUP_ERROR: failed to drop ${db}" >&2
      cleanup_err=1
    fi
  done
  local remaining
  remaining="$(docker exec -i "${CONTAINER}" psql -U supabase_admin -d postgres -v ON_ERROR_STOP=1 -t -A -c \
    "SELECT count(*) FROM pg_database WHERE datname LIKE 'dawam_mig_%_${SUFFIX}';" | tr -d '[:space:]')"
  if [[ $? -ne 0 || "${remaining}" != "0" ]]; then
    echo "CLEANUP_ERROR: ${remaining:-unknown} migration scratch database(s) remain!" >&2
    cleanup_err=1
  fi
  if [[ "${main_exit}" -ne 0 ]]; then
    exit "${main_exit}"
  fi
  if [[ "${cleanup_err}" -ne 0 ]]; then
    exit 1
  fi
}
trap cleanup EXIT

prepare_db() {
  local db="$1"
  psql_exec postgres -c "CREATE DATABASE \"${db}\" TEMPLATE template0;" >/dev/null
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
  || '|' || (SELECT count(*) FROM information_schema.columns WHERE table_schema='public' AND table_name='branches' AND column_name='verification_radius_m')::text
  || '|' || (SELECT count(*) FROM information_schema.columns WHERE table_schema='public' AND table_name='policy_versions' AND column_name='verification_radius_m')::text
  || '|' || (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='private' AND p.proname='build_punch_receipt')::text
  || '|' || (SELECT count(*) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='private' AND p.proname='parse_verification_radius')::text;
")"
if [[ "${CLEAN_CHECK}" != "1|1|1|1|1" ]]; then
  echo "Clean migration check failed: ${CLEAN_CHECK}" >&2
  exit 1
fi
echo "CLEAN_REPLAY_OK migrations=${COUNT_CLEAN}"

echo "=== 2. Upgrade replay (001..030 -> seed legacy data -> 031..032+) on ${UPGRADE_030_DB} ==="
prepare_db "${UPGRADE_030_DB}"
for f in "${MIGRATIONS_DIR}"/*.sql; do
  base="$(basename "${f}")"
  if [[ "${base}" > "202612240030_closed_month_guard.sql" ]]; then
    continue
  fi
  apply_migration_file "${UPGRADE_030_DB}" "${f}"
done

psql_exec "${UPGRADE_030_DB}" <<'SQL' >/dev/null
INSERT INTO auth.users (id, email) VALUES ('11111111-1111-1111-1111-111111111111', 'upg030@example.test');
INSERT INTO public.companies (id, owner_id, name) VALUES ('22222222-2222-2222-2222-222222222222', '11111111-1111-1111-1111-111111111111', 'Upgrade 030 Co');
INSERT INTO public.branches (company_id, id, name, latitude, longitude) VALUES ('22222222-2222-2222-2222-222222222222', '33333333-3333-3333-3333-333333333333', 'Legacy Maadi', 30.0444, 31.2357);
INSERT INTO public.sessions (company_id, id, branch_id, validity, state) VALUES ('22222222-2222-2222-2222-222222222222', '35000000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333', tstzrange(now() - interval '1 hour', now() + interval '4 hours', '[)'), 'active');
INSERT INTO public.policy_versions (company_id, id, branch_id, session_id, revision, requires_qr, requires_location, lat, lng)
VALUES ('22222222-2222-2222-2222-222222222222', '36000000-0000-0000-0000-000000000001', '33333333-3333-3333-3333-333333333333', '35000000-0000-0000-0000-000000000001', 1, false, true, 30.0444, 31.2357);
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

COUNT_FWD_030=0
for f in "${MIGRATIONS_DIR}"/*.sql; do
  base="$(basename "${f}")"
  if [[ ! "${base}" > "202612240030_closed_month_guard.sql" ]]; then
    continue
  fi
  apply_migration_file "${UPGRADE_030_DB}" "${f}"
  COUNT_FWD_030=$((COUNT_FWD_030 + 1))
done

RES_030="$(psql_exec "${UPGRADE_030_DB}" -q -t -A -c "
UPDATE public.branches SET name = 'Renamed Branch' WHERE id = '33333333-3333-3333-3333-333333333333';
SELECT p.branch_name || '|' || b.verification_radius_m::text || '|' || pv.verification_radius_m::text
FROM public.punches p
JOIN public.branches b ON b.id = p.branch_id
JOIN public.policy_versions pv ON pv.id = '36000000-0000-0000-0000-000000000001'
WHERE p.id = '77777777-7777-7777-7777-777777777777';
")"
if [[ "${RES_030}" != "Legacy Maadi|50|50" ]]; then
  echo "Upgrade from 030 failed: expected 'Legacy Maadi|50|50', got '${RES_030}'" >&2
  exit 1
fi
echo "UPGRADE_FROM_030_OK forward_migrations=${COUNT_FWD_030} result=${RES_030}"

echo "=== 3. Upgrade replay (001..031 -> seed 031 data -> 032+) on ${UPGRADE_031_DB} ==="
prepare_db "${UPGRADE_031_DB}"
for f in "${MIGRATIONS_DIR}"/*.sql; do
  base="$(basename "${f}")"
  if [[ "${base}" > "202612240031_punch_receipt_branch_name.sql" ]]; then
    continue
  fi
  apply_migration_file "${UPGRADE_031_DB}" "${f}"
done

psql_exec "${UPGRADE_031_DB}" <<'SQL' >/dev/null
INSERT INTO auth.users (id, email) VALUES ('11111111-1111-1111-1111-111111111112', 'upg031@example.test');
INSERT INTO public.companies (id, owner_id, name) VALUES ('22222222-2222-2222-2222-222222222223', '11111111-1111-1111-1111-111111111112', 'Upgrade 031 Co');
INSERT INTO public.branches (company_id, id, name, latitude, longitude) VALUES ('22222222-2222-2222-2222-222222222223', '33333333-3333-3333-3333-333333333334', 'Nasr City', 30.0561, 31.3301);
INSERT INTO public.sessions (company_id, id, branch_id, validity, state) VALUES ('22222222-2222-2222-2222-222222222223', '35000000-0000-0000-0000-000000000002', '33333333-3333-3333-3333-333333333334', tstzrange(now() - interval '1 hour', now() + interval '4 hours', '[)'), 'active');
INSERT INTO public.policy_versions (company_id, id, branch_id, session_id, revision, requires_qr, requires_location, lat, lng)
VALUES ('22222222-2222-2222-2222-222222222223', '36000000-0000-0000-0000-000000000002', '33333333-3333-3333-3333-333333333334', '35000000-0000-0000-0000-000000000002', 1, true, true, 30.0561, 31.3301);
SQL

COUNT_FWD_031=0
for f in "${MIGRATIONS_DIR}"/*.sql; do
  base="$(basename "${f}")"
  if [[ ! "${base}" > "202612240031_punch_receipt_branch_name.sql" ]]; then
    continue
  fi
  apply_migration_file "${UPGRADE_031_DB}" "${f}"
  COUNT_FWD_031=$((COUNT_FWD_031 + 1))
done

RES_031="$(psql_exec "${UPGRADE_031_DB}" -q -t -A -c "
SELECT b.verification_radius_m::text || '|' || pv.verification_radius_m::text
FROM public.branches b
JOIN public.policy_versions pv ON pv.branch_id = b.id
WHERE b.id = '33333333-3333-3333-3333-333333333334';
")"
if [[ "${RES_031}" != "50|50" ]]; then
  echo "Upgrade from 031 failed: expected '50|50', got '${RES_031}'" >&2
  exit 1
fi
echo "UPGRADE_FROM_031_OK forward_migrations=${COUNT_FWD_031} result=${RES_031}"
