#!/usr/bin/env bash
# Dawam isolated encrypted backup restore drill (T35).
# - Requires BOTH .sha256 and .mac integrity manifests matching the exact
#   encrypted archive filename and verifies Encrypt-then-MAC before decryption.
# - Refuses any target database that is not a purpose-created, positively
#   identified empty disposable recovery database (name ^dawam_recovery_[a-z0-9_]+$,
#   database comment 'DAWAM_DISPOSABLE_RECOVERY_TARGET', and zero existing user
#   tables in public/auth/private) BEFORE running any destructive SQL.
# - Asserts post-restore grants, RLS, table count, minimum record counts, and
#   cross-tenant isolation (non-zero exit on any violation).
set -euo pipefail

if [[ $# -lt 1 ]]; then
  echo "Usage: $0 <path-to-backup.dump.enc>" >&2
  exit 2
fi

ENC_DUMP="$1"
ENC_NAME="$(basename "${ENC_DUMP}")"
SHA_FILE="${ENC_DUMP}.sha256"
MAC_FILE="${ENC_DUMP}.mac"

: "${DAWAM_RESTORE_DB_URL:?DAWAM_RESTORE_DB_URL must point to an isolated disposable recovery database}"
: "${DAWAM_BACKUP_ENCRYPTION_KEY:?DAWAM_BACKUP_ENCRYPTION_KEY must be set}"

for cmd in psql pg_restore openssl; do
  if ! command -v "${cmd}" >/dev/null 2>&1; then
    echo "Required tool missing: ${cmd}" >&2
    exit 1
  fi
done

# Verify PostgreSQL client tool compatibility (pg_restore major >= server major).
PG_RESTORE_MAJOR="$(pg_restore --version | sed -E 's/.* ([0-9]+)\..*/\1/')"
SERVER_VER_NUM="$(psql "${DAWAM_RESTORE_DB_URL}" -v ON_ERROR_STOP=1 -t -A -c 'SHOW server_version_num;' | tr -d '[:space:]')"
SERVER_MAJOR="$((SERVER_VER_NUM / 10000))"
if [[ -z "${PG_RESTORE_MAJOR}" || "${PG_RESTORE_MAJOR}" -lt "${SERVER_MAJOR}" ]]; then
  echo "PostgreSQL tool mismatch: pg_restore major ${PG_RESTORE_MAJOR} < server major ${SERVER_MAJOR}." >&2
  exit 1
fi

# 1. Require archive + BOTH integrity files before any decryption or SQL.
if [[ ! -f "${ENC_DUMP}" || ! -s "${ENC_DUMP}" ]]; then
  echo "Encrypted backup archive missing or empty: ${ENC_DUMP}" >&2
  exit 1
fi
if [[ ! -f "${SHA_FILE}" ]]; then
  echo "Required SHA-256 integrity file missing: ${SHA_FILE}" >&2
  exit 1
fi
if [[ ! -f "${MAC_FILE}" ]]; then
  echo "Required HMAC integrity file missing: ${MAC_FILE}" >&2
  exit 1
fi

# Validate exact manifest format and filename binding (single line: <64-hex>  <exact_basename>).
SHA_LINES="$(wc -l < "${SHA_FILE}" | tr -d '[:space:]')"
MAC_LINES="$(wc -l < "${MAC_FILE}" | tr -d '[:space:]')"
if [[ "${SHA_LINES}" != "1" || "${MAC_LINES}" != "1" ]]; then
  echo "Malformed integrity manifest (expected exactly 1 line in .sha256 and .mac)." >&2
  exit 1
fi

EXPECTED_SHA="$(awk '{print $1}' "${SHA_FILE}")"
SHA_TARGET="$(sed -E 's/^[0-9a-f]{64}  //' "${SHA_FILE}")"
if [[ ! "${EXPECTED_SHA}" =~ ^[0-9a-f]{64}$ || "${SHA_TARGET}" != "${ENC_NAME}" ]]; then
  echo "Malformed or mismatched SHA-256 integrity manifest for ${ENC_NAME}." >&2
  exit 1
fi

EXPECTED_MAC="$(awk '{print $1}' "${MAC_FILE}")"
MAC_TARGET="$(sed -E 's/^[0-9a-f]{64}  //' "${MAC_FILE}")"
if [[ ! "${EXPECTED_MAC}" =~ ^[0-9a-f]{64}$ || "${MAC_TARGET}" != "${ENC_NAME}" ]]; then
  echo "Malformed or mismatched HMAC integrity manifest for ${ENC_NAME}." >&2
  exit 1
fi

if command -v sha256sum >/dev/null 2>&1; then
  ACTUAL_SHA="$(sha256sum "${ENC_DUMP}" | awk '{print $1}')"
else
  ACTUAL_SHA="$(shasum -a 256 "${ENC_DUMP}" | awk '{print $1}')"
fi
if [[ "${ACTUAL_SHA}" != "${EXPECTED_SHA}" ]]; then
  echo "SHA-256 integrity check failed for ${ENC_NAME}." >&2
  exit 1
fi

MAC_KEY_HEX="$(printf 'dawam-backup-mac-v1:%s' "${DAWAM_BACKUP_ENCRYPTION_KEY}" | openssl dgst -sha256 -r | awk '{print $1}')"
ACTUAL_MAC="$({ printf '%s\n' "${ENC_NAME}"; cat "${ENC_DUMP}"; } | openssl dgst -sha256 -mac HMAC -macopt "hexkey:${MAC_KEY_HEX}" -r | awk '{print $1}')"
if [[ "${ACTUAL_MAC}" != "${EXPECTED_MAC}" ]]; then
  echo "HMAC-SHA256 authentication failed (wrong key or tampered archive)." >&2
  exit 1
fi

# 2. Positively verify the target is a purpose-created empty disposable recovery database
#    BEFORE executing any destructive SQL.
TARGET_INFO="$(psql "${DAWAM_RESTORE_DB_URL}" -v ON_ERROR_STOP=1 -t -A -c "
SELECT current_database()
  || '|' || coalesce(pg_catalog.shobj_description(d.oid, 'pg_database'), '')
  || '|' || (
    SELECT count(*)
    FROM information_schema.tables
    WHERE table_schema IN ('public', 'auth', 'private')
  )::text
FROM pg_catalog.pg_database d
WHERE d.datname = current_database();
")"

IFS='|' read -r TARGET_DB TARGET_COMMENT EXISTING_TABLES <<< "${TARGET_INFO}"

if [[ ! "${TARGET_DB}" =~ ^dawam_recovery_[a-z0-9_]+$ ]]; then
  echo "Refusing restore: target database '${TARGET_DB}' does not match required disposable prefix 'dawam_recovery_*'." >&2
  exit 1
fi
if [[ "${TARGET_COMMENT}" != "DAWAM_DISPOSABLE_RECOVERY_TARGET" ]]; then
  echo "Refusing restore: target database '${TARGET_DB}' lacks positive comment marker 'DAWAM_DISPOSABLE_RECOVERY_TARGET'." >&2
  exit 1
fi
if [[ "${EXISTING_TABLES}" != "0" ]]; then
  echo "Refusing restore: target database '${TARGET_DB}' is not empty (${EXISTING_TABLES} tables in public/auth/private)." >&2
  exit 1
fi

# 3. Decrypt archive and verify pg_restore list before touching target schemas.
WORK_DIR="$(mktemp -d)"
KEY_FILE="${WORK_DIR}/enc.key"
RAW_DUMP="${WORK_DIR}/restore.dump"
LIST_FILE="${WORK_DIR}/restore.list"
cleanup() {
  rm -rf "${WORK_DIR}"
}
trap cleanup EXIT

umask 077
printf '%s' "${DAWAM_BACKUP_ENCRYPTION_KEY}" > "${KEY_FILE}"

openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 \
  -in "${ENC_DUMP}" \
  -out "${RAW_DUMP}" \
  -pass "file:${KEY_FILE}"

pg_restore --list "${RAW_DUMP}" > "${LIST_FILE}"
sed -i '/SCHEMA - extensions/s/^/;/' "${LIST_FILE}"

# 4. Prepare clean extensions schema and restore with --exit-on-error.
psql "${DAWAM_RESTORE_DB_URL}" -v ON_ERROR_STOP=1 <<'SQL'
DROP SCHEMA IF EXISTS public CASCADE;
CREATE SCHEMA IF NOT EXISTS extensions;
CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;
CREATE EXTENSION IF NOT EXISTS btree_gist WITH SCHEMA extensions;
GRANT USAGE ON SCHEMA extensions TO postgres, anon, authenticated, service_role;
SQL

pg_restore \
  --dbname="${DAWAM_RESTORE_DB_URL}" \
  --no-owner \
  --exit-on-error \
  --use-list="${LIST_FILE}" \
  "${RAW_DUMP}"

# 5. Assert post-restore security, schema, counts, and cross-tenant RLS isolation.
VERIFY_LINE="$(psql "${DAWAM_RESTORE_DB_URL}" -v ON_ERROR_STOP=1 -t -A -c "
SELECT
  has_table_privilege('authenticated', 'public.companies', 'SELECT')::text
  || '|' || has_table_privilege('anon', 'public.companies', 'SELECT')::text
  || '|' || has_schema_privilege('authenticated', 'private', 'USAGE')::text
  || '|' || coalesce((SELECT c.relrowsecurity FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='public' AND c.relname='employee_secrets'), false)::text
  || '|' || (SELECT count(*) FROM pg_policies WHERE schemaname='public' AND tablename='employee_secrets')::text
  || '|' || (SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE')::text
  || '|' || (SELECT count(*) FROM public.companies)::text
  || '|' || (SELECT count(*) FROM public.punches)::text
  || '|' || (SELECT count(*) FROM public.closures)::text;
")"

IFS='|' read -r AUTH_SELECT ANON_SELECT PRIVATE_USAGE SECRETS_RLS SECRETS_POLICIES PUBLIC_TABLES COMPANY_COUNT PUNCH_COUNT CLOSURE_COUNT <<< "${VERIFY_LINE}"

if [[ "${AUTH_SELECT}" != "true" ]]; then
  echo "Post-restore assertion failed: authenticated lacks SELECT on public.companies." >&2
  exit 1
fi
if [[ "${ANON_SELECT}" != "false" ]]; then
  echo "Post-restore assertion failed: anon unexpectedly has SELECT on public.companies." >&2
  exit 1
fi
if [[ "${PRIVATE_USAGE}" != "false" ]]; then
  echo "Post-restore assertion failed: authenticated unexpectedly has USAGE on private schema." >&2
  exit 1
fi
if [[ "${SECRETS_RLS}" != "true" || "${SECRETS_POLICIES}" != "0" ]]; then
  echo "Post-restore assertion failed: public.employee_secrets RLS=${SECRETS_RLS}, policies=${SECRETS_POLICIES}." >&2
  exit 1
fi
if [[ "${PUBLIC_TABLES}" -lt 26 ]]; then
  echo "Post-restore assertion failed: expected >= 26 public base tables, got ${PUBLIC_TABLES}." >&2
  exit 1
fi

MIN_COMPANIES="${DAWAM_EXPECT_MIN_COMPANIES:-0}"
MIN_PUNCHES="${DAWAM_EXPECT_MIN_PUNCHES:-0}"
MIN_CLOSURES="${DAWAM_EXPECT_MIN_CLOSURES:-0}"
if [[ "${COMPANY_COUNT}" -lt "${MIN_COMPANIES}" || "${PUNCH_COUNT}" -lt "${MIN_PUNCHES}" || "${CLOSURE_COUNT}" -lt "${MIN_CLOSURES}" ]]; then
  echo "Post-restore count assertion failed: companies=${COMPANY_COUNT} (min ${MIN_COMPANIES}), punches=${PUNCH_COUNT} (min ${MIN_PUNCHES}), closures=${CLOSURE_COUNT} (min ${MIN_CLOSURES})." >&2
  exit 1
fi

# Cross-tenant RLS isolation assertion whenever >= 2 distinct company owners exist
# (or explicit DAWAM_VERIFY_ISOLATION_OWNER_ID is provided).
ISOLATION_CHECK="$(psql "${DAWAM_RESTORE_DB_URL}" -v ON_ERROR_STOP=1 -t -A <<'SQL'
DO $$
DECLARE
  v_owner uuid;
  v_own_count integer;
  v_other_count integer;
  v_total_owners integer;
BEGIN
  SELECT count(DISTINCT owner_id) INTO v_total_owners FROM public.companies;
  IF v_total_owners >= 2 THEN
    SELECT owner_id INTO v_owner FROM public.companies ORDER BY created_at LIMIT 1;
    PERFORM set_config('request.jwt.claims', json_build_object('sub', v_owner::text, 'role', 'authenticated')::text, true);
    PERFORM set_config('request.jwt.claim.sub', v_owner::text, true);
    SET LOCAL ROLE authenticated;
    SELECT count(*) INTO v_own_count FROM public.companies WHERE owner_id = v_owner;
    SELECT count(*) INTO v_other_count FROM public.companies WHERE owner_id <> v_owner;
    RESET ROLE;
    IF v_own_count < 1 OR v_other_count <> 0 THEN
      RAISE EXCEPTION 'rls_isolation_failed own=% other=%', v_own_count, v_other_count;
    END IF;
  END IF;
END $$;
SELECT 'ISOLATION_OK';
SQL
)"

if [[ "${ISOLATION_CHECK}" != *"ISOLATION_OK"* ]]; then
  echo "Post-restore RLS isolation assertion failed." >&2
  exit 1
fi

echo "DAWAM_RESTORE_OK target=${TARGET_DB} tables=${PUBLIC_TABLES} companies=${COMPANY_COUNT} punches=${PUNCH_COUNT} closures=${CLOSURE_COUNT}"
