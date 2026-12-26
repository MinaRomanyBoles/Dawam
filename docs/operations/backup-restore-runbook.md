# Dawam Automated Encrypted Backup & Isolated Restore Runbook (T35)

## 1. Recovery Objectives & Security Controls

| Parameter | Target / Policy |
|---|---|
| RPO | ≤ 24 hours (scheduled twice daily at `02:00` and `14:00` UTC for retry margin) |
| RTO | ≤ 8 hours (local verified restore drill completed in ~9 seconds) |
| Scope | PostgreSQL custom dump (`-Fc`) of schemas `public`, `auth`, `private`, and `extensions` |
| Encryption | AES-256-CBC with random salt and PBKDF2 (`200,000` iterations) via OpenSSL |
| Integrity | SHA-256 checksum sidecar (`.sha256`) + pre-upload decryption/list validation |
| Storage | Private external S3-compatible object storage (separate from GitHub source). **Never** upload backups to the public repository, public GitHub Actions artifacts, or Releases |
| Secret Custody | Encryption passphrase stored separately from the storage credentials (owner password manager + dedicated GitHub Actions secret) |
| Retention | Keep 14 daily backups + 6 monthly snapshots via bucket lifecycle rules |

## 2. Activation Requirements (External Dependencies)

To enable `.github/workflows/scheduled-backup.yml` for production:
1. Provision a private object storage bucket (e.g., S3, Cloudflare R2, or Backblaze B2) with public access blocked and lifecycle retention enabled.
2. Configure GitHub repository secrets:
   - `DAWAM_BACKUP_DB_URL` — direct read/dump PostgreSQL URI for Dawam (`kchpjxxrixxsbiaueojt`)
   - `DAWAM_BACKUP_ENCRYPTION_KEY` — high-entropy passphrase (32+ bytes hex, stored in owner's separate secret vault)
   - `DAWAM_BACKUP_S3_URI` — e.g., `s3://dawam-private-backups/prod`
   - `DAWAM_BACKUP_S3_ENDPOINT` — optional custom S3 endpoint (for R2/B2)
   - `DAWAM_BACKUP_S3_ACCESS_KEY_ID` and `DAWAM_BACKUP_S3_SECRET_ACCESS_KEY` (bucket write-only IAM scope)
3. Set repository variable `DAWAM_BACKUP_ENABLED=true` (and optional `DAWAM_BACKUP_S3_REGION`).
4. Configure GitHub Actions workflow failure notifications to the operations owner.

## 3. Running Backup & Isolated Restore Drills

### Create an Encrypted Backup
```bash
export DAWAM_DB_URL="postgresql://..."
export DAWAM_BACKUP_ENCRYPTION_KEY="<from-secret-vault>"
export DAWAM_BACKUP_S3_URI="s3://dawam-private-backups/prod"
bash scripts/backup_dawam_db.sh
```

### Restore into a Clean Isolated Database (Never Over Production)
1. Provision an empty recovery PostgreSQL instance with external SMTP and scheduled jobs disabled.
2. Download the `.dump.enc` and `.dump.enc.sha256` files from private storage.
3. Run:
   ```bash
   export DAWAM_RESTORE_DB_URL="postgresql://..."
   export DAWAM_BACKUP_ENCRYPTION_KEY="<from-secret-vault>"
   bash scripts/restore_dawam_db.sh /path/to/dawam-backup-<timestamp>.dump.enc
   ```
4. Verify:
   - SHA-256 verification and `pg_restore --exit-on-error` succeeded.
   - Latest known closure/punch rows exist and counts match expectations.
   - `anon` has no `SELECT` on `public.companies`; `authenticated` has no `USAGE` on `private`.
   - RLS isolates a dedicated test manager's company from other companies.
   - A test GoTrue instance pointed at the restored database returns `/health` = 200 and logs in the dedicated test identity.
   - Redeploy `prepare-punch` and `record-punch` and confirm `dawam-recover-due-work` schedule before cutover.
