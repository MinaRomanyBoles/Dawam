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
RECOVERY_DB="dawam_recovery_ok_${SUFFIX}"
UNMARKED_DB="dawam_unmarked_${SUFFIX}"
NONEMPTY_REC_DB="dawam_recovery_dirty_${SUFFIX}"
BADGRANT_DB="dawam_recovery_bad_${SUFFIX}"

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

cleanup() {
  for db in "${SRC_DB}" "${RECOVERY_DB}" "${UNMARKED_DB}" "${NONEMPTY_REC_DB}" "${BADGRANT_DB}"; do
    docker exec -i "${CONTAINER}" psql -U "${DB_USER}" -d postgres -c \
      "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname = '${db}' AND pid <> pg_backend_pid(); DROP DATABASE IF EXISTS ${db};" >/dev/null 2>&1 || true
  done
  rm -rf "${WORK}"
}
trap cleanup EXIT

# Install fake aws CLI test double supporting controlled failure modes via FAKE_AWS_MODE.
cat > "${FAKE_BIN}/aws" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
ROOT="${FAKE_AWS_S3_DIR:?}"
MODE="${FAKE_AWS_MODE:-ok}"

# Strip optional --endpoint-url <val>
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

# Build a clean synthetic source DB with 2 isolated companies so backup/restore tests
# never depend on or touch working database data.
psql_admin postgres -c "CREATE DATABASE ${SRC_DB} TEMPLATE template0;" >/dev/null
psql_admin "${SRC_DB}" <<'SQL' >/dev/null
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
    sed 's/^SELECT cron\.schedule/-- skipped: SELECT cron.schedule/' "${f}" | psql_admin "${SRC_DB}" >/dev/null
  else
    psql_admin "${SRC_DB}" < "${f}" >/dev/null
  fi
done

psql_admin "${SRC_DB}" <<'SQL' >/dev/null
INSERT INTO auth.users (id, email) VALUES
  ('10000000-0000-0000-0000-000000000001', 'bkp-a@example.test'),
  ('10000000-0000-0000-0000-000000000002', 'bkp-b@example.test');
INSERT INTO public.companies (id, owner_id, name) VALUES
  ('20000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', 'Backup Co A'),
  ('20000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000002', 'Backup Co B');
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

assert_fail "backup fails when remote sha256 manifest is tampered" \
  env DAWAM_BACKUP_S3_URI="s3://dawam-private/prod" FAKE_AWS_MODE="tamper_remote_sha" bash scripts/backup_dawam_db.sh

assert_fail "backup fails when remote mac manifest is missing" \
  env DAWAM_BACKUP_S3_URI="s3://dawam-private/prod" FAKE_AWS_MODE="drop_remote_mac" bash scripts/backup_dawam_db.sh

assert_pass "backup succeeds with verified remote upload" \
  env DAWAM_BACKUP_S3_URI="s3://dawam-private/prod" FAKE_AWS_MODE="ok" bash scripts/backup_dawam_db.sh

rm -f "${BACKUP_DIR}"/*
assert_pass "backup succeeds in explicit --local-only mode" \
  env -u DAWAM_BACKUP_S3_URI bash scripts/backup_dawam_db.sh --local-only

ENC_ARCHIVE="$(ls -1 "${BACKUP_DIR}"/*.dump.enc | head -n 1)"

# Prepare target databases for refusal + happy-path tests.
psql_admin postgres -c "CREATE DATABASE ${UNMARKED_DB} TEMPLATE template0;" >/dev/null
psql_admin "${UNMARKED_DB}" -c "CREATE TABLE public.unrelated_sentinel (id int PRIMARY KEY); INSERT INTO public.unrelated_sentinel VALUES (42);" >/dev/null

psql_admin postgres -c "CREATE DATABASE ${NONEMPTY_REC_DB} TEMPLATE template0;" -c "COMMENT ON DATABASE ${NONEMPTY_REC_DB} IS 'DAWAM_DISPOSABLE_RECOVERY_TARGET';" >/dev/null
psql_admin "${NONEMPTY_REC_DB}" -c "CREATE TABLE public.other_app_data (id int PRIMARY KEY); INSERT INTO public.other_app_data VALUES (99);" >/dev/null

psql_admin postgres -c "CREATE DATABASE ${RECOVERY_DB} TEMPLATE template0;" -c "COMMENT ON DATABASE ${RECOVERY_DB} IS 'DAWAM_DISPOSABLE_RECOVERY_TARGET';" >/dev/null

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

# --- Restore happy path into purpose-created disposable recovery DB ---
assert_pass "restore succeeds into clean marked dawam_recovery_* DB and passes RLS/grant/count assertions" \
  env DAWAM_RESTORE_DB_URL="${BASE_URL}/${RECOVERY_DB}" DAWAM_EXPECT_MIN_COMPANIES=2 bash scripts/restore_dawam_db.sh "${ENC_ARCHIVE}"

# --- Post-restore grant assertion failure test (synthetic broken privilege dump) ---
psql_admin "${SRC_DB}" -c "GRANT SELECT ON public.companies TO anon;" >/dev/null
rm -f "${BACKUP_DIR}"/*
bash scripts/backup_dawam_db.sh --local-only >/dev/null
BAD_ARCHIVE="$(ls -1 "${BACKUP_DIR}"/*.dump.enc | head -n 1)"
psql_admin postgres -c "CREATE DATABASE ${BADGRANT_DB} TEMPLATE template0;" -c "COMMENT ON DATABASE ${BADGRANT_DB} IS 'DAWAM_DISPOSABLE_RECOVERY_TARGET';" >/dev/null
assert_fail "restore fails when post-restore anon grant invariant is violated" \
  env DAWAM_RESTORE_DB_URL="${BASE_URL}/${BADGRANT_DB}" bash scripts/restore_dawam_db.sh "${BAD_ARCHIVE}"

echo "ALL_BACKUP_RESTORE_REGRESSIONS_PASS"
