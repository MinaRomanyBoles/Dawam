#!/usr/bin/env bash
# Dawam automated encrypted PostgreSQL backup (Stage 5 / T35).
# Produces a custom-format pg_dump covering public, auth, private, and extensions,
# encrypts it with AES-256-CBC + PBKDF2, writes a SHA-256 integrity manifest,
# and optionally uploads ONLY to private external S3-compatible object storage.
# Never commit dumps, keys, or upload backups to public artifacts/releases.
set -euo pipefail

: "${DAWAM_DB_URL:?DAWAM_DB_URL must be set (PostgreSQL connection URI)}"
: "${DAWAM_BACKUP_ENCRYPTION_KEY:?DAWAM_BACKUP_ENCRYPTION_KEY must be set}"

OUT_DIR="${DAWAM_BACKUP_DIR:-/tmp/dawam-backups}"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
BASE_NAME="dawam-backup-${STAMP}"
RAW_DUMP="${OUT_DIR}/${BASE_NAME}.dump"
ENC_DUMP="${OUT_DIR}/${BASE_NAME}.dump.enc"
SHA_FILE="${OUT_DIR}/${BASE_NAME}.dump.enc.sha256"
KEY_FILE="$(mktemp)"

cleanup() {
  rm -f "${RAW_DUMP}" "${KEY_FILE}"
}
trap cleanup EXIT

umask 077
mkdir -p "${OUT_DIR}"
printf '%s' "${DAWAM_BACKUP_ENCRYPTION_KEY}" > "${KEY_FILE}"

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
  (cd "${OUT_DIR}" && sha256sum "${BASE_NAME}.dump.enc" > "${SHA_FILE}")
else
  (cd "${OUT_DIR}" && shasum -a 256 "${BASE_NAME}.dump.enc" > "${SHA_FILE}")
fi

# Verify decryption header readability before declaring backup healthy.
openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 \
  -in "${ENC_DUMP}" \
  -pass "file:${KEY_FILE}" | pg_restore --list >/dev/null

if [[ -n "${DAWAM_BACKUP_S3_URI:-}" ]]; then
  AWS_ARGS=()
  if [[ -n "${DAWAM_BACKUP_S3_ENDPOINT:-}" ]]; then
    AWS_ARGS+=(--endpoint-url "${DAWAM_BACKUP_S3_ENDPOINT}")
  fi
  aws "${AWS_ARGS[@]}" s3 cp "${ENC_DUMP}" "${DAWAM_BACKUP_S3_URI%/}/${BASE_NAME}.dump.enc" --no-progress
  aws "${AWS_ARGS[@]}" s3 cp "${SHA_FILE}" "${DAWAM_BACKUP_S3_URI%/}/${BASE_NAME}.dump.enc.sha256" --no-progress
fi

echo "DAWAM_BACKUP_OK file=${ENC_DUMP} sha256=$(awk '{print $1}' "${SHA_FILE}")"
