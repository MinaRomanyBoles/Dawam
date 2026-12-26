#!/usr/bin/env bash
# Dawam automated encrypted PostgreSQL backup (T35).
# - Dumps schemas public, auth, private, extensions via pg_dump --format=custom.
# - Encrypts with AES-256-CBC + PBKDF2 (200,000 iterations) and writes BOTH
#   a SHA-256 checksum (.sha256) and a domain-separated HMAC-SHA256 tag (.mac)
#   binding the exact archive filename and ciphertext (Encrypt-then-MAC).
# - Requires a private remote S3 destination (DAWAM_BACKUP_S3_URI) by default
#   and verifies uploaded objects + integrity manifests remotely before printing
#   DAWAM_BACKUP_OK.
# - Local-only mode is allowed ONLY when explicitly requested via --local-only
#   or DAWAM_BACKUP_LOCAL_ONLY=true.
# Never commit dumps/keys or upload backups to public artifacts or releases.
set -euo pipefail

LOCAL_ONLY="${DAWAM_BACKUP_LOCAL_ONLY:-false}"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --local-only)
      LOCAL_ONLY="true"
      shift
      ;;
    *)
      echo "Unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

: "${DAWAM_DB_URL:?DAWAM_DB_URL must be set (PostgreSQL connection URI)}"
: "${DAWAM_BACKUP_ENCRYPTION_KEY:?DAWAM_BACKUP_ENCRYPTION_KEY must be set}"

for cmd in pg_dump pg_restore psql openssl; do
  if ! command -v "${cmd}" >/dev/null 2>&1; then
    echo "Required tool missing: ${cmd}" >&2
    exit 1
  fi
done

# Verify PostgreSQL client tool compatibility (pg_dump major >= server major).
PG_DUMP_MAJOR="$(pg_dump --version | sed -E 's/.* ([0-9]+)\..*/\1/')"
SERVER_VER_NUM="$(psql "${DAWAM_DB_URL}" -v ON_ERROR_STOP=1 -t -A -c 'SHOW server_version_num;' | tr -d '[:space:]')"
SERVER_MAJOR="$((SERVER_VER_NUM / 10000))"
if [[ -z "${PG_DUMP_MAJOR}" || "${PG_DUMP_MAJOR}" -lt "${SERVER_MAJOR}" ]]; then
  echo "PostgreSQL tool mismatch: pg_dump major ${PG_DUMP_MAJOR} < server major ${SERVER_MAJOR}." >&2
  exit 1
fi

if [[ "${LOCAL_ONLY}" != "true" ]]; then
  if [[ -z "${DAWAM_BACKUP_S3_URI:-}" || "${DAWAM_BACKUP_S3_URI}" != s3://* ]]; then
    echo "DAWAM_BACKUP_S3_URI must be set to a private s3:// destination (or pass --local-only for an explicit local drill)." >&2
    exit 1
  fi
  if ! command -v aws >/dev/null 2>&1; then
    echo "Required tool missing for remote backup upload: aws" >&2
    exit 1
  fi
fi

OUT_DIR="${DAWAM_BACKUP_DIR:-/tmp/dawam-backups}"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
RAND_TAG="$(openssl rand -hex 4)"
BASE_NAME="dawam-backup-${STAMP}-${RAND_TAG}"
ENC_NAME="${BASE_NAME}.dump.enc"
SHA_NAME="${ENC_NAME}.sha256"
MAC_NAME="${ENC_NAME}.mac"

RAW_DUMP="${OUT_DIR}/${BASE_NAME}.dump"
ENC_DUMP="${OUT_DIR}/${ENC_NAME}"
SHA_FILE="${OUT_DIR}/${SHA_NAME}"
MAC_FILE="${OUT_DIR}/${MAC_NAME}"
WORK_DIR="$(mktemp -d)"
KEY_FILE="${WORK_DIR}/enc.key"

cleanup() {
  rm -f "${RAW_DUMP}"
  rm -rf "${WORK_DIR}"
}
trap cleanup EXIT

umask 077
mkdir -p "${OUT_DIR}"
printf '%s' "${DAWAM_BACKUP_ENCRYPTION_KEY}" > "${KEY_FILE}"

# Derive a separate domain-separated MAC key from the encryption key.
MAC_KEY_HEX="$(printf 'dawam-backup-mac-v1:%s' "${DAWAM_BACKUP_ENCRYPTION_KEY}" | openssl dgst -sha256 -r | awk '{print $1}')"

pg_dump "${DAWAM_DB_URL}" \
  --format=custom \
  --no-owner \
  --schema=public \
  --schema=auth \
  --schema=private \
  --schema=extensions \
  --file="${RAW_DUMP}"

openssl enc -aes-256-cbc -salt -pbkdf2 -iter 200000 \
  -in "${RAW_DUMP}" \
  -out "${ENC_DUMP}" \
  -pass "file:${KEY_FILE}"

rm -f "${RAW_DUMP}"

if command -v sha256sum >/dev/null 2>&1; then
  SHA_HEX="$(sha256sum "${ENC_DUMP}" | awk '{print $1}')"
else
  SHA_HEX="$(shasum -a 256 "${ENC_DUMP}" | awk '{print $1}')"
fi
printf '%s  %s\n' "${SHA_HEX}" "${ENC_NAME}" > "${SHA_FILE}"

# Encrypt-then-MAC: HMAC-SHA256 over exact filename + newline + ciphertext bytes.
MAC_HEX="$({ printf '%s\n' "${ENC_NAME}"; cat "${ENC_DUMP}"; } | openssl dgst -sha256 -mac HMAC -macopt "hexkey:${MAC_KEY_HEX}" -r | awk '{print $1}')"
printf '%s  %s\n' "${MAC_HEX}" "${ENC_NAME}" > "${MAC_FILE}"

# Verify local decryption and pg_restore archive readability before upload.
openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 \
  -in "${ENC_DUMP}" \
  -pass "file:${KEY_FILE}" | pg_restore --list >/dev/null

LOCAL_SIZE="$(wc -c < "${ENC_DUMP}" | tr -d '[:space:]')"
if [[ -z "${LOCAL_SIZE}" || "${LOCAL_SIZE}" -le 0 ]]; then
  echo "Encrypted backup archive is empty." >&2
  exit 1
fi

if [[ "${LOCAL_ONLY}" != "true" ]]; then
  AWS_ARGS=()
  if [[ -n "${DAWAM_BACKUP_S3_ENDPOINT:-}" ]]; then
    AWS_ARGS+=(--endpoint-url "${DAWAM_BACKUP_S3_ENDPOINT}")
  fi

  DEST_BASE="${DAWAM_BACKUP_S3_URI%/}"
  S3_NO_SCHEME="${DEST_BASE#s3://}"
  S3_BUCKET="${S3_NO_SCHEME%%/*}"
  S3_PREFIX=""
  if [[ "${S3_NO_SCHEME}" == */* ]]; then
    S3_PREFIX="${S3_NO_SCHEME#*/}/"
  fi

  aws "${AWS_ARGS[@]}" s3 cp "${ENC_DUMP}" "${DEST_BASE}/${ENC_NAME}" --no-progress
  aws "${AWS_ARGS[@]}" s3 cp "${SHA_FILE}" "${DEST_BASE}/${SHA_NAME}" --no-progress
  aws "${AWS_ARGS[@]}" s3 cp "${MAC_FILE}" "${DEST_BASE}/${MAC_NAME}" --no-progress

  # Verify the encrypted object remotely (exists + exact byte size).
  REMOTE_SIZE="$(aws "${AWS_ARGS[@]}" s3api head-object \
    --bucket "${S3_BUCKET}" \
    --key "${S3_PREFIX}${ENC_NAME}" \
    --query 'ContentLength' \
    --output text | tr -d '[:space:]')"
  if [[ "${REMOTE_SIZE}" != "${LOCAL_SIZE}" ]]; then
    echo "Remote encrypted archive verification failed: expected ${LOCAL_SIZE} bytes, got '${REMOTE_SIZE}'." >&2
    exit 1
  fi

  # Download and verify the ACTUAL remote encrypted archive contents against the
  # local SHA-256 digest and HMAC (catches even a different file of the same size).
  REMOTE_ENC="${WORK_DIR}/remote_archive.dump.enc"
  aws "${AWS_ARGS[@]}" s3 cp "${DEST_BASE}/${ENC_NAME}" "${REMOTE_ENC}" --no-progress
  if command -v sha256sum >/dev/null 2>&1; then
    REMOTE_SHA_HEX="$(sha256sum "${REMOTE_ENC}" | awk '{print $1}')"
  else
    REMOTE_SHA_HEX="$(shasum -a 256 "${REMOTE_ENC}" | awk '{print $1}')"
  fi
  if [[ "${REMOTE_SHA_HEX}" != "${SHA_HEX}" ]]; then
    echo "Remote encrypted archive content mismatch: expected sha256=${SHA_HEX}, got '${REMOTE_SHA_HEX}'." >&2
    exit 1
  fi
  REMOTE_MAC_HEX="$({ printf '%s\n' "${ENC_NAME}"; cat "${REMOTE_ENC}"; } | openssl dgst -sha256 -mac HMAC -macopt "hexkey:${MAC_KEY_HEX}" -r | awk '{print $1}')"
  if [[ "${REMOTE_MAC_HEX}" != "${MAC_HEX}" ]]; then
    echo "Remote encrypted archive HMAC verification failed." >&2
    exit 1
  fi

  # Download and byte-compare both remote integrity files against local manifests.
  aws "${AWS_ARGS[@]}" s3 cp "${DEST_BASE}/${SHA_NAME}" "${WORK_DIR}/remote.sha256" --no-progress
  aws "${AWS_ARGS[@]}" s3 cp "${DEST_BASE}/${MAC_NAME}" "${WORK_DIR}/remote.mac" --no-progress
  if ! cmp -s "${SHA_FILE}" "${WORK_DIR}/remote.sha256"; then
    echo "Remote .sha256 integrity manifest mismatch." >&2
    exit 1
  fi
  if ! cmp -s "${MAC_FILE}" "${WORK_DIR}/remote.mac"; then
    echo "Remote .mac integrity manifest mismatch." >&2
    exit 1
  fi

  echo "DAWAM_BACKUP_OK mode=remote uri=${DEST_BASE}/${ENC_NAME} size=${LOCAL_SIZE} sha256=${SHA_HEX}"
else
  echo "DAWAM_BACKUP_OK mode=local_only file=${ENC_DUMP} size=${LOCAL_SIZE} sha256=${SHA_HEX}"
fi
