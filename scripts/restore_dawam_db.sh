#!/usr/bin/env bash
# Dawam isolated encrypted backup restore drill (Stage 5 / T35).
# Restores an encrypted backup produced by scripts/backup_dawam_db.sh into a
# CLEAN, ISOLATED target recovery database (never over production or working DB).
set -euo pipefail

if [[ $# -lt 1 ]]; then
  echo "Usage: $0 <path-to-backup.dump.enc>" >&2
  exit 2
fi

ENC_DUMP="$1"
SHA_FILE="${ENC_DUMP}.sha256"
: "${DAWAM_RESTORE_DB_URL:?DAWAM_RESTORE_DB_URL must point to an isolated empty recovery database}"
: "${DAWAM_BACKUP_ENCRYPTION_KEY:?DAWAM_BACKUP_ENCRYPTION_KEY must be set}"

if [[ ! -f "${ENC_DUMP}" ]]; then
  echo "Encrypted backup not found: ${ENC_DUMP}" >&2
  exit 1
fi

if [[ -f "${SHA_FILE}" ]]; then
  DIR_NAME="$(dirname "${ENC_DUMP}")"
  BASE_SHA="$(basename "${SHA_FILE}")"
  if command -v sha256sum >/dev/null 2>&1; then
    (cd "${DIR_NAME}" && sha256sum -c "${BASE_SHA}")
  else
    (cd "${DIR_NAME}" && shasum -a 256 -c "${BASE_SHA}")
  fi
fi

# Safety check: refuse to restore into a database that already has Dawam public tables.
EXISTING_TABLES="$(psql "${DAWAM_RESTORE_DB_URL}" -v ON_ERROR_STOP=1 -t -A -c \
  "SELECT count(*) FROM information_schema.tables WHERE table_schema = 'public' AND table_name IN ('companies', 'punches', 'closures');")"
if [[ "${EXISTING_TABLES}" != "0" ]]; then
  echo "Refusing to restore into non-empty Dawam database (found ${EXISTING_TABLES} core tables)." >&2
  exit 1
fi

WORK_DIR="$(mktemp -d)"
KEY_FILE="${WORK_DIR}/key"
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

psql "${DAWAM_RESTORE_DB_URL}" -v ON_ERROR_STOP=1 <<'SQL'
DROP SCHEMA IF EXISTS public CASCADE;
CREATE SCHEMA IF NOT EXISTS extensions;
CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;
CREATE EXTENSION IF NOT EXISTS btree_gist WITH SCHEMA extensions;
GRANT USAGE ON SCHEMA extensions TO postgres, anon, authenticated, service_role;
SQL

pg_restore --list "${RAW_DUMP}" > "${LIST_FILE}"
sed -i '/SCHEMA - extensions/s/^/;/' "${LIST_FILE}"

pg_restore \
  --dbname="${DAWAM_RESTORE_DB_URL}" \
  --no-owner \
  --exit-on-error \
  --use-list="${LIST_FILE}" \
  "${RAW_DUMP}"

# Verify critical security and data invariants on the restored database.
VERIFY_LINE="$(psql "${DAWAM_RESTORE_DB_URL}" -v ON_ERROR_STOP=1 -t -A -c "
SELECT
  has_table_privilege('authenticated', 'public.companies', 'SELECT')::text
  || '|' || has_table_privilege('anon', 'public.companies', 'SELECT')::text
  || '|' || has_schema_privilege('authenticated', 'private', 'USAGE')::text
  || '|' || (SELECT count(*) FROM public.companies)::text
  || '|' || (SELECT count(*) FROM public.closures)::text;
")"

echo "DAWAM_RESTORE_OK verify=${VERIFY_LINE}"
