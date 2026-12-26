#!/usr/bin/env bash
# Regression test suite for scripts/backup_dawam_db.sh and scripts/restore_dawam_db.sh (T35).
# Uses test doubles (fake aws CLI) and purpose-created disposable databases inside
# the local Supabase Postgres container. Never modifies or resets the working DB.
set -euo pipefail

CONTAINER="${DAWAM_PG_CONTAINER:-supabase_db_dawam_app}"
DB_HOST="${DAWAM_PG_HOST:-127.0.0.1}"
DB_PORT="${DAWAM_PG_PORT:-54322}"
DB_USER="${DAWAM_PG_USER:-supabase_admin}"
DB_PASS="${DAWAM_PG_PASS:-postgres}"
BASE_URL="postgresql://${DB_USER}:${DB_PASS}@${DB_HOST}:${DB_PORT}"

SUFFIX="$(date -u +%s)_$$"
SRC_DB="dawam_bkp_src_${SUFFIX}"
SINGLE_OWNER_SRC_DB="dawam_bkp_one_${SUFFIX}"
RECOVERY_DB="dawam_recovery_ok_${SUFFIX}"
RECOVERY_SINGLE_FAIL_DB="dawam_recovery_onefail_${SUFFIX}"
RECOVERY_SINGLE_FIX_DB="dawam_recovery_onefix_${SUFFIX}"
UNMARKED_DB="dawam_unmarked_${SUFFIX}"
NONEMPTY_REC_DB="dawam_recovery_dirty_${SUFFIX}"
BADGRANT_DB="dawam_recovery_bad_${SUFFIX}"

ALL_SCRATCH_DBS=(
  "${SRC_DB}"
  "${SINGLE_OWNER_SRC_DB}"
  "${RECOVERY_DB}"
  "${RECOVERY_SINGLE_FAIL_DB}"
  "${RECOVERY_SINGLE_FIX_DB}"
  "${UNMARKED_DB}"
  "${NONEMPTY_REC_DB}"
  "${BADGRANT_DB}"
)

WORK="$(mktemp -d)"
FAKE_BIN="${WORK}/bin"
FAKE_S3="${WORK}/fake-s3"
BACKUP_DIR="${WORK}/backups"
mkdir -p "${FAKE_BIN}" "${FAKE_S3}" "${BACKUP_DIR}"

# Ensure pg_dump/pg_restore/psql match the container's PostgreSQL major version.
PG_IMAGE="$(docker inspect --format '{{.Config.Image}}' "${CONTAINER}")"
HOST_PG_MAJOR="$(pg_dump --version 2>/dev/null | sed -E 's/.* ([0-9]+)\..*/\1/' || echo 0)"
CONTAINER_PG_MAJOR="$(docker exec "${CONTAINER}" pg_dump --version | sed -E 's/.* ([0-9]+)\..*/\1/')"
if [[ "${HOST_PG_MAJOR}" -lt "${CONTAINER_PG_MAJOR}" ]]; then
  for tool in pg_dump pg_restore psql; do
    cat > "${FAKE_BIN}/${tool}" <<WRAP
#!/usr/bin/env bash
set -euo pipefail
exec docker run --rm -i --network host -v "${WORK}:${WORK}" -v "/tmp:/tmp" "${PG_IMAGE}" ${tool} "\$@"
WRAP
    chmod +x "${FAKE_BIN}/${tool}"
  done
fi

psql_admin() {
  local db="$1"
  shift
  docker exec -i "${CONTAINER}" psql -U "${DB_USER}" -d "${db}" -v ON_ERROR_STOP=1 "$@"
}

# Split database cleanup into separate requests (terminate, then DROP DATABASE),
# surface every cleanup error, and verify zero current-run scratch DBs remain.
cleanup() {
  local main_exit=$?
  local cleanup_err=0
  set +e

  for db in "${ALL_SCRATCH_DBS[@]}"; do
    docker exec -i "${CONTAINER}" psql -U "${DB_USER}" -d postgres -v ON_ERROR_STOP=1 -c \
      "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname = '${db}' AND pid <> pg_backend_pid();" >/dev/null
    if [[ $? -ne 0 ]]; then
      echo "CLEANUP_ERROR: failed to terminate backends for ${db}" >&2
      cleanup_err=1
    fi

    docker exec -i "${CONTAINER}" psql -U "${DB_USER}" -d postgres -v ON_ERROR_STOP=1 -c \
      "DROP DATABASE IF EXISTS \"${db}\";" >/dev/null
    if [[ $? -ne 0 ]]; then
      echo "CLEANUP_ERROR: failed to drop scratch database ${db}" >&2
      cleanup_err=1
    fi
  done

  local remaining
  remaining="$(docker exec -i "${CONTAINER}" psql -U "${DB_USER}" -d postgres -v ON_ERROR_STOP=1 -t -A -c \
    "SELECT count(*) FROM pg_database WHERE datname LIKE '%_${SUFFIX}';" | tr -d '[:space:]')"
  if [[ $? -ne 0 || "${remaining}" != "0" ]]; then
    echo "CLEANUP_ERROR: ${remaining:-unknown} scratch database(s) with suffix _${SUFFIX} still remain!" >&2
    cleanup_err=1
  fi

  rm -rf "${WORK}"
  if [[ $? -ne 0 ]]; then
    echo "CLEANUP_ERROR: failed to remove temp dir ${WORK}" >&2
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

# Install fake aws CLI test double supporting controlled failure modes via FAKE_AWS_MODE.
cat > "${FAKE_BIN}/aws" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
ROOT="${FAKE_AWS_S3_DIR:?}"
MODE="${FAKE_AWS_MODE:-ok}"

ARGS=()
while [[ $# -gt 0 ]]; do
  if [[ "$1" == "--endpoint-url" ]]; then
    shift 2
    continue
  fi
  ARGS+=("$1")
  shift
done

svc="${ARGS[0]:-}"
op="${ARGS[1]:-}"

if [[ "${svc}" == "s3" && "${op}" == "cp" ]]; then
  src="${ARGS[2]}"
  dst="${ARGS[3]}"
  if [[ "${src}" != s3://* && "${dst}" == s3://* ]]; then
    [[ "${MODE}" == "fail_upload" ]] && exit 1
    rel="${dst#s3://}"
    mkdir -p "$(dirname "${ROOT}/${rel}")"
    cp "${src}" "${ROOT}/${rel}"
    if [[ "${MODE}" == "tamper_remote_sha" && "${dst}" == *.sha256 ]]; then
      printf '0000000000000000000000000000000000000000000000000000000000000000  wrong.dump.enc\n' > "${ROOT}/${rel}"
    fi
    if [[ "${MODE}" == "drop_remote_mac" && "${dst}" == *.mac ]]; then
      rm -f "${ROOT}/${rel}"
    fi
    if [[ "${MODE}" == "same_size_substitute" && "${dst}" == *.dump.enc ]]; then
      # Replace remote encrypted archive with a different file of the EXACT SAME byte size.
      sz="$(wc -c < "${ROOT}/${rel}" | tr -d '[:space:]')"
      head -c "${sz}" /dev/zero | tr '\0' 'Z' > "${ROOT}/${rel}"
    fi
    exit 0
  elif [[ "${src}" == s3://* && "${dst}" != s3://* ]]; then
    rel="${src#s3://}"
    [[ -f "${ROOT}/${rel}" ]] || exit 1
    cp "${ROOT}/${rel}" "${dst}"
    exit 0
  fi
elif [[ "${svc}" == "s3api" && "${op}" == "head-object" ]]; then
  [[ "${MODE}" == "missing_remote_obj" ]] && exit 1
  bucket=""
  key=""
  i=2
  while [[ $i -lt ${#ARGS[@]} ]]; do
    case "${ARGS[$i]}" in
      --bucket) bucket="${ARGS[$((i+1))]}"; i=$((i+2)) ;;
      --key) key="${ARGS[$((i+1))]}"; i=$((i+2)) ;;
      *) i=$((i+1)) ;;
    esac
  done
  path="${ROOT}/${bucket}/${key}"
  [[ -f "${path}" ]] || exit 1
  if [[ "${MODE}" == "wrong_remote_size" ]]; then
    echo "1"
    exit 0
  fi
  wc -c < "${path}" | tr -d '[:space:]'
  exit 0
fi

echo "Unsupported fake aws call: ${ARGS[*]}" >&2
exit 2
EOF
chmod +x "${FAKE_BIN}/aws"

assert_fail() {
  local label="$1"
  shift
  local out
  if out="$("$@" 2>&1)"; then
    echo "FAIL [${label}]: expected failure, but succeeded. Output: ${out}" >&2
    exit 1
  fi
  if [[ "${out}" == *"DAWAM_BACKUP_OK"* || "${out}" == *"DAWAM_RESTORE_OK"* ]]; then
    echo "FAIL [${label}]: printed misleading OK marker on failure: ${out}" >&2
    exit 1
  fi
  echo "PASS [${label}]"
}

assert_pass() {
  local label="$1"
  shift
  local out
  if ! out="$("$@" 2>&1)"; then
    echo "FAIL [${label}]: expected success, got error: ${out}" >&2
    exit 1
  fi
  echo "PASS [${label}]"
}

assert_pass_contains() {
  local label="$1"
  local needle="$2"
  shift 2
  local out
  if ! out="$("$@" 2>&1)"; then
    echo "FAIL [${label}]: expected success, got error: ${out}" >&2
    exit 1
  fi
  if [[ "${out}" != *"${needle}"* ]]; then
    echo "FAIL [${label}]: expected output to contain '${needle}', got: ${out}" >&2
    exit 1
  fi
  echo "PASS [${label}]"
}

seed_schema() {
  local db="$1"
  psql_admin postgres -c "CREATE DATABASE \"${db}\" TEMPLATE template0;" >/dev/null
  psql_admin "${db}" <<'SQL' >/dev/null
CREATE SCHEMA IF NOT EXISTS auth;
CREATE SCHEMA IF NOT EXISTS extensions;
CREATE TABLE IF NOT EXISTS auth.users (id uuid PRIMARY KEY, email text);
CREATE OR REPLACE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$
  SELECT nullif(current_setting('request.jwt.claim.sub', true), '')::uuid;
$$;
GRANT USAGE ON SCHEMA auth TO postgres, anon, authenticated, service_role;
GRANT SELECT ON auth.users TO postgres, service_role;
GRANT USAGE ON SCHEMA extensions TO postgres, anon, authenticated, service_role;
SQL
  for f in supabase/migrations/*.sql; do
    if grep -q "cron.schedule" "${f}"; then
      sed 's/^SELECT cron\.schedule/-- skipped: SELECT cron.schedule/' "${f}" | psql_admin "${db}" >/dev/null
    else
      psql_admin "${db}" < "${f}" >/dev/null
    fi
  done
}

# Build clean two-owner source DB with branch, employee, recent punch, and closure.
seed_schema "${SRC_DB}"
psql_admin "${SRC_DB}" <<'SQL' >/dev/null
INSERT INTO auth.users (id, email) VALUES
  ('10000000-0000-0000-0000-000000000001', 'bkp-a@example.test'),
  ('10000000-0000-0000-0000-000000000002', 'bkp-b@example.test');
INSERT INTO public.companies (id, owner_id, name) VALUES
  ('20000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', 'Backup Co A'),
  ('20000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000002', 'Backup Co B');
INSERT INTO public.branches (company_id, id, name, latitude, longitude, verification_radius_m) VALUES
  ('20000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000001', 'HQ A', 30.0444, 31.2357, 35),
  ('20000000-0000-0000-0000-000000000002', '30000000-0000-0000-0000-000000000002', 'HQ B', 30.0444, 31.2357, 80);
INSERT INTO public.employees (company_id, id, employee_code, name) VALUES
  ('20000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000001', '880001', 'Backup Emp A');
INSERT INTO public.employee_secrets (company_id, employee_id, pin_hash, credential_version) VALUES
  ('20000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000001', extensions.crypt('123456', extensions.gen_salt('bf')), 1);
INSERT INTO public.assignments (company_id, id, employee_id, branch_id, active_dates, entry_reason) VALUES
  ('20000000-0000-0000-0000-000000000001', '50000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000001', daterange('2026-01-01', NULL, '[)'), 'hire');
INSERT INTO public.shift_instances (company_id, id, assignment_id, employee_id, branch_id, workday, starts_at, ends_at, day_kind) VALUES
  ('20000000-0000-0000-0000-000000000001', '60000000-0000-0000-0000-000000000001', '50000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000001', current_date, now() - interval '2 hours', now() + interval '6 hours', 'work');
INSERT INTO public.punches (company_id, id, employee_id, branch_id, branch_name, assignment_id, shift_id, action, occurred_at, source, actor_id, reason) VALUES
  ('20000000-0000-0000-0000-000000000001', '70000000-0000-0000-0000-000000000001', '40000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000001', 'HQ A', '50000000-0000-0000-0000-000000000001', '60000000-0000-0000-0000-000000000001', 'IN', now() - interval '15 minutes', 'manual', '10000000-0000-0000-0000-000000000001', 'backup verification seed');
INSERT INTO public.branch_periods (company_id, id, branch_id, month_start, source_version, state) VALUES
  ('20000000-0000-0000-0000-000000000001', '75000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000001', DATE '2026-11-01', 1, 'closed');
INSERT INTO public.closures (company_id, id, period_id, revision, source_version, closed_by, closed_at, snapshot) VALUES
  ('20000000-0000-0000-0000-000000000001', '80000000-0000-0000-0000-000000000001', '75000000-0000-0000-0000-000000000001', 1, 1, '10000000-0000-0000-0000-000000000001', now() - interval '1 day', '{}'::jsonb);
SQL

# Build single-owner source DB to verify we NEVER silently claim restored isolation with <2 owners.
seed_schema "${SINGLE_OWNER_SRC_DB}"
psql_admin "${SINGLE_OWNER_SRC_DB}" <<'SQL' >/dev/null
INSERT INTO auth.users (id, email) VALUES ('10000000-0000-0000-0000-000000000001', 'bkp-only@example.test');
INSERT INTO public.companies (id, owner_id, name) VALUES
  ('20000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', 'Single Owner Co');
SQL

export PATH="${FAKE_BIN}:${PATH}"
export FAKE_AWS_S3_DIR="${FAKE_S3}"
export DAWAM_DB_URL="${BASE_URL}/${SRC_DB}"
export DAWAM_BACKUP_DIR="${BACKUP_DIR}"
export DAWAM_BACKUP_ENCRYPTION_KEY="test-dawam-backup-key-0123456789abcdef"

# --- Backup failure & success tests ---
assert_fail "backup refuses missing destination in default mode" \
  env -u DAWAM_BACKUP_S3_URI -u DAWAM_BACKUP_LOCAL_ONLY bash scripts/backup_dawam_db.sh

assert_fail "backup fails when remote upload fails" \
  env DAWAM_BACKUP_S3_URI="s3://dawam-private/prod" FAKE_AWS_MODE="fail_upload" bash scripts/backup_dawam_db.sh

assert_fail "backup fails when remote encrypted object is missing" \
  env DAWAM_BACKUP_S3_URI="s3://dawam-private/prod" FAKE_AWS_MODE="missing_remote_obj" bash scripts/backup_dawam_db.sh

assert_fail "backup fails when remote encrypted object size mismatches" \
  env DAWAM_BACKUP_S3_URI="s3://dawam-private/prod" FAKE_AWS_MODE="wrong_remote_size" bash scripts/backup_dawam_db.sh

assert_fail "backup fails when remote archive is substituted with a different file of the exact same size" \
  env DAWAM_BACKUP_S3_URI="s3://dawam-private/prod" FAKE_AWS_MODE="same_size_substitute" bash scripts/backup_dawam_db.sh

assert_fail "backup fails when remote sha256 manifest is tampered" \
  env DAWAM_BACKUP_S3_URI="s3://dawam-private/prod" FAKE_AWS_MODE="tamper_remote_sha" bash scripts/backup_dawam_db.sh

assert_fail "backup fails when remote mac manifest is missing" \
  env DAWAM_BACKUP_S3_URI="s3://dawam-private/prod" FAKE_AWS_MODE="drop_remote_mac" bash scripts/backup_dawam_db.sh

assert_pass "backup succeeds with verified remote upload and content digest" \
  env DAWAM_BACKUP_S3_URI="s3://dawam-private/prod" FAKE_AWS_MODE="ok" bash scripts/backup_dawam_db.sh

rm -f "${BACKUP_DIR}"/*
assert_pass "backup succeeds in explicit --local-only mode" \
  env -u DAWAM_BACKUP_S3_URI bash scripts/backup_dawam_db.sh --local-only

ENC_ARCHIVE="$(ls -1 "${BACKUP_DIR}"/*.dump.enc | head -n 1)"

# Single-owner backup archive
SINGLE_DIR="${WORK}/single-backup"
mkdir -p "${SINGLE_DIR}"
DAWAM_DB_URL="${BASE_URL}/${SINGLE_OWNER_SRC_DB}" DAWAM_BACKUP_DIR="${SINGLE_DIR}" \
  bash scripts/backup_dawam_db.sh --local-only >/dev/null
SINGLE_ARCHIVE="$(ls -1 "${SINGLE_DIR}"/*.dump.enc | head -n 1)"

# Prepare target databases for refusal + happy-path tests.
psql_admin postgres -c "CREATE DATABASE \"${UNMARKED_DB}\" TEMPLATE template0;" >/dev/null
psql_admin "${UNMARKED_DB}" -c "CREATE TABLE public.unrelated_sentinel (id int PRIMARY KEY); INSERT INTO public.unrelated_sentinel VALUES (42);" >/dev/null

psql_admin postgres -c "CREATE DATABASE \"${NONEMPTY_REC_DB}\" TEMPLATE template0;" >/dev/null
psql_admin postgres -c "COMMENT ON DATABASE \"${NONEMPTY_REC_DB}\" IS 'DAWAM_DISPOSABLE_RECOVERY_TARGET';" >/dev/null
psql_admin "${NONEMPTY_REC_DB}" -c "CREATE TABLE public.other_app_data (id int PRIMARY KEY); INSERT INTO public.other_app_data VALUES (99);" >/dev/null

psql_admin postgres -c "CREATE DATABASE \"${RECOVERY_DB}\" TEMPLATE template0;" >/dev/null
psql_admin postgres -c "COMMENT ON DATABASE \"${RECOVERY_DB}\" IS 'DAWAM_DISPOSABLE_RECOVERY_TARGET';" >/dev/null

psql_admin postgres -c "CREATE DATABASE \"${RECOVERY_SINGLE_FAIL_DB}\" TEMPLATE template0;" >/dev/null
psql_admin postgres -c "COMMENT ON DATABASE \"${RECOVERY_SINGLE_FAIL_DB}\" IS 'DAWAM_DISPOSABLE_RECOVERY_TARGET';" >/dev/null

psql_admin postgres -c "CREATE DATABASE \"${RECOVERY_SINGLE_FIX_DB}\" TEMPLATE template0;" >/dev/null
psql_admin postgres -c "COMMENT ON DATABASE \"${RECOVERY_SINGLE_FIX_DB}\" IS 'DAWAM_DISPOSABLE_RECOVERY_TARGET';" >/dev/null

# --- Restore refusal tests (integrity, key, target safety) ---
cp "${ENC_ARCHIVE}" "${WORK}/no-sha.dump.enc"
cp "${ENC_ARCHIVE}.mac" "${WORK}/no-sha.dump.enc.mac"
assert_fail "restore fails when .sha256 is absent" \
  env DAWAM_RESTORE_DB_URL="${BASE_URL}/${RECOVERY_DB}" bash scripts/restore_dawam_db.sh "${WORK}/no-sha.dump.enc"

cp "${ENC_ARCHIVE}" "${WORK}/no-mac.dump.enc"
cp "${ENC_ARCHIVE}.sha256" "${WORK}/no-mac.dump.enc.sha256"
assert_fail "restore fails when .mac is absent" \
  env DAWAM_RESTORE_DB_URL="${BASE_URL}/${RECOVERY_DB}" bash scripts/restore_dawam_db.sh "${WORK}/no-mac.dump.enc"

cp "${ENC_ARCHIVE}" "${WORK}/bad-name.dump.enc"
cp "${ENC_ARCHIVE}.sha256" "${WORK}/bad-name.dump.enc.sha256"
cp "${ENC_ARCHIVE}.mac" "${WORK}/bad-name.dump.enc.mac"
assert_fail "restore fails when integrity manifest filename mismatches" \
  env DAWAM_RESTORE_DB_URL="${BASE_URL}/${RECOVERY_DB}" bash scripts/restore_dawam_db.sh "${WORK}/bad-name.dump.enc"

assert_fail "restore fails on wrong encryption key" \
  env DAWAM_RESTORE_DB_URL="${BASE_URL}/${RECOVERY_DB}" DAWAM_BACKUP_ENCRYPTION_KEY="wrong-key" bash scripts/restore_dawam_db.sh "${ENC_ARCHIVE}"

cp "${ENC_ARCHIVE}" "${WORK}/tampered.dump.enc"
printf 'X' >> "${WORK}/tampered.dump.enc"
sed "s/$(basename "${ENC_ARCHIVE}")/tampered.dump.enc/" "${ENC_ARCHIVE}.sha256" > "${WORK}/tampered.dump.enc.sha256"
sed "s/$(basename "${ENC_ARCHIVE}")/tampered.dump.enc/" "${ENC_ARCHIVE}.mac" > "${WORK}/tampered.dump.enc.mac"
assert_fail "restore fails on tampered ciphertext" \
  env DAWAM_RESTORE_DB_URL="${BASE_URL}/${RECOVERY_DB}" bash scripts/restore_dawam_db.sh "${WORK}/tampered.dump.enc"

assert_fail "restore refuses postgres database" \
  env DAWAM_RESTORE_DB_URL="${BASE_URL}/postgres" bash scripts/restore_dawam_db.sh "${ENC_ARCHIVE}"

assert_fail "restore refuses unmarked database with unrelated data" \
  env DAWAM_RESTORE_DB_URL="${BASE_URL}/${UNMARKED_DB}" bash scripts/restore_dawam_db.sh "${ENC_ARCHIVE}"
SENTINEL_1="$(psql_admin "${UNMARKED_DB}" -t -A -c "SELECT id FROM public.unrelated_sentinel;")"
if [[ "${SENTINEL_1}" != "42" ]]; then
  echo "FAIL: unmarked database was altered!" >&2
  exit 1
fi
echo "PASS [unmarked database untouched]"

assert_fail "restore refuses non-empty marked recovery database" \
  env DAWAM_RESTORE_DB_URL="${BASE_URL}/${NONEMPTY_REC_DB}" bash scripts/restore_dawam_db.sh "${ENC_ARCHIVE}"
SENTINEL_2="$(psql_admin "${NONEMPTY_REC_DB}" -t -A -c "SELECT id FROM public.other_app_data;")"
if [[ "${SENTINEL_2}" != "99" ]]; then
  echo "FAIL: non-empty recovery database was altered!" >&2
  exit 1
fi
echo "PASS [non-empty marked recovery database untouched]"

# --- Tenant isolation honesty tests (< 2 owners) ---
assert_fail "restore refuses to claim isolation passed when restored DB has <2 owners" \
  env DAWAM_RESTORE_DB_URL="${BASE_URL}/${RECOVERY_SINGLE_FAIL_DB}" bash scripts/restore_dawam_db.sh "${SINGLE_ARCHIVE}"

assert_pass_contains "restore with <2 owners succeeds ONLY with DAWAM_ALLOW_FIXTURE_ISOLATION=true and labels scope" \
  "isolation_scope=local_fixture_bidirectional_only(restored_owners=1)" \
  env DAWAM_RESTORE_DB_URL="${BASE_URL}/${RECOVERY_SINGLE_FIX_DB}" DAWAM_ALLOW_FIXTURE_ISOLATION="true" bash scripts/restore_dawam_db.sh "${SINGLE_ARCHIVE}"

# --- Restore happy path into purpose-created disposable recovery DB ---
# Checks restored counts, recent punch, closure, bidirectional 2-owner isolation, and Auth login mock/live.
AUTH_MOCK_PORT="$((18000 + ($$ % 10000)))"
python3 - "${AUTH_MOCK_PORT}" <<'PY' >/dev/null 2>&1 &
import http.server, json, sys
port = int(sys.argv[1])
class H(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        length = int(self.headers.get("Content-Length", "0"))
        body = json.loads(self.rfile.read(length) or b"{}")
        if body.get("email") == "bkp-a@example.test" and body.get("password") == "ValidRestorePass!1":
            out = json.dumps({"access_token": "tok-verified", "token_type": "bearer"}).encode()
            self.send_response(200)
        else:
            out = json.dumps({"error": "invalid_grant"}).encode()
            self.send_response(400)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(out)))
        self.end_headers()
        self.wfile.write(out)
    def log_message(self, *args):
        pass
http.server.HTTPServer(("127.0.0.1", port), H).handle_request()
PY
AUTH_MOCK_PID=$!
sleep 0.3

assert_pass_contains "restore succeeds into clean marked DB with bidirectional restored isolation, recent punches, closures, and Auth login" \
  "isolation_scope=restored_owners_bidirectional(owners=2) auth_login=verified_http_200" \
  env DAWAM_RESTORE_DB_URL="${BASE_URL}/${RECOVERY_DB}" \
      DAWAM_EXPECT_MIN_COMPANIES=2 \
      DAWAM_EXPECT_MIN_BRANCHES=2 \
      DAWAM_EXPECT_MIN_EMPLOYEES=1 \
      DAWAM_EXPECT_MIN_PUNCHES=1 \
      DAWAM_EXPECT_MIN_CLOSURES=1 \
      DAWAM_EXPECT_RECENT_PUNCH_HOURS=2 \
      DAWAM_REQUIRE_AUTH_LOGIN=true \
      DAWAM_AUTH_LOGIN_URL="http://127.0.0.1:${AUTH_MOCK_PORT}/auth/v1/token?grant_type=password" \
      DAWAM_AUTH_ANON_KEY="test-anon-key" \
      DAWAM_AUTH_TEST_EMAIL="bkp-a@example.test" \
      DAWAM_AUTH_TEST_PASSWORD="ValidRestorePass!1" \
      bash scripts/restore_dawam_db.sh "${ENC_ARCHIVE}"
wait "${AUTH_MOCK_PID}" 2>/dev/null || true

# --- Post-restore grant assertion failure test ---
psql_admin "${SRC_DB}" -c "GRANT SELECT ON public.companies TO anon;" >/dev/null
rm -f "${BACKUP_DIR}"/*
bash scripts/backup_dawam_db.sh --local-only >/dev/null
BAD_ARCHIVE="$(ls -1 "${BACKUP_DIR}"/*.dump.enc | head -n 1)"
psql_admin postgres -c "CREATE DATABASE \"${BADGRANT_DB}\" TEMPLATE template0;" >/dev/null
psql_admin postgres -c "COMMENT ON DATABASE \"${BADGRANT_DB}\" IS 'DAWAM_DISPOSABLE_RECOVERY_TARGET';" >/dev/null
assert_fail "restore fails when post-restore anon grant invariant is violated" \
  env DAWAM_RESTORE_DB_URL="${BASE_URL}/${BADGRANT_DB}" bash scripts/restore_dawam_db.sh "${BAD_ARCHIVE}"

echo "ALL_BACKUP_RESTORE_REGRESSIONS_PASS"
