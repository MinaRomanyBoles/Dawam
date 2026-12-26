# Dawam Automated Encrypted Backup & Isolated Restore Runbook (T35)

## 1. Recovery Objectives & Security Controls

| Parameter | Target / Policy |
|---|---|
| RPO | ≤ 24 hours (scheduled twice daily at `02:00` and `14:00` UTC for retry margin) |
| RTO | ≤ 8 hours (local verified restore drill completed in ~9 seconds) |
| Scope | PostgreSQL custom dump (`-Fc`) of schemas `public`, `auth`, `private`, and `extensions` |
| Encryption & Integrity | AES-256-CBC (PBKDF2 200,000 iterations) + Encrypt-then-MAC (`HMAC-SHA256` with domain-separated key in `.mac`) + exact-filename `.sha256` checksum |
| PostgreSQL Compatibility | Enforces `pg_dump` / `pg_restore` major version ≥ server major version (PostgreSQL 17 client) |
| Remote Verification | Scheduled/default mode fails unless `DAWAM_BACKUP_S3_URI` (`s3://...`) is configured, upload succeeds, remote `ContentLength` matches local bytes, and downloaded remote `.sha256` and `.mac` match byte-for-byte. Local-only mode requires explicit `--local-only` / `DAWAM_BACKUP_LOCAL_ONLY=true` |
| Storage | Private external S3-compatible object storage (separate from GitHub source). **Never** upload backups to the public repository, public GitHub Actions artifacts, or Releases |
| Secret Custody | Encryption passphrase stored separately from the storage credentials (owner password manager + dedicated GitHub Actions secret) |
| Retention | Keep 14 daily backups + 6 monthly snapshots via bucket lifecycle rules |

## 2. Pre-Merge Scheduling Note

GitHub Actions `schedule:` workflows only run from the repository's default branch (`main`). Before PR #1 is merged:
- Do **not** merge the application PR early merely to trigger a schedule.
- Either run `scripts/backup_dawam_db.sh` from an authorized external scheduler using least-privilege private storage credentials, **or** open an independently reviewed backup-only PR targeting `main`.
- Ensure exactly one active production schedule exists and enable `DAWAM_BACKUP_ENABLED=true` only when the GitHub path is ready.

## 3. Activation Requirements (External Dependencies)

To enable `.github/workflows/scheduled-backup.yml` for production:
1. Provision a private object storage bucket (e.g., S3, Cloudflare R2, or Backblaze B2) with public access blocked and lifecycle retention enabled.
2. Configure GitHub repository secrets:
   - `DAWAM_BACKUP_DB_URL` — direct PostgreSQL URI for Dawam (`kchpjxxrixxsbiaueojt`)
   - `DAWAM_BACKUP_ENCRYPTION_KEY` — high-entropy passphrase (32+ bytes hex, stored in owner's separate secret vault)
   - `DAWAM_BACKUP_S3_URI` — e.g., `s3://dawam-private-backups/prod`
   - `DAWAM_BACKUP_S3_ENDPOINT` — optional custom S3 endpoint (for R2/B2)
   - `DAWAM_BACKUP_S3_ACCESS_KEY_ID` and `DAWAM_BACKUP_S3_SECRET_ACCESS_KEY` (least-privilege bucket scope)
3. Set repository variable `DAWAM_BACKUP_ENABLED=true` (and optional `DAWAM_BACKUP_S3_REGION`).
4. Configure workflow failure and missed-run notifications to the operations owner.

## 4. Running Backup & Isolated Restore Drills

### Create an Encrypted Backup (Remote Verified)
```bash
export DAWAM_DB_URL="postgresql://..."
export DAWAM_BACKUP_ENCRYPTION_KEY="<from-secret-vault>"
export DAWAM_BACKUP_S3_URI="s3://dawam-private-backups/prod"
bash scripts/backup_dawam_db.sh
```
For an explicit local-only drill without remote upload, pass `--local-only`.

### Restore into a Clean, Purpose-Created Disposable Recovery Database (Never Over Production)
1. Provision an empty isolated recovery PostgreSQL database named `dawam_recovery_<id>` with external SMTP and scheduled jobs disabled, and explicitly mark it:
   ```sql
   CREATE DATABASE dawam_recovery_drill_01 TEMPLATE template0;
   COMMENT ON DATABASE dawam_recovery_drill_01 IS 'DAWAM_DISPOSABLE_RECOVERY_TARGET';
   ```
   `scripts/restore_dawam_db.sh` **refuses** any database lacking the `dawam_recovery_*` prefix, the `DAWAM_DISPOSABLE_RECOVERY_TARGET` comment marker, or zero existing user tables in `public`/`auth`/`private` before running any destructive SQL.
2. Download the `.dump.enc`, `.dump.enc.sha256`, and `.dump.enc.mac` files from private storage.
3. Run:
   ```bash
   export DAWAM_RESTORE_DB_URL="postgresql://.../dawam_recovery_drill_01"
   export DAWAM_BACKUP_ENCRYPTION_KEY="<from-secret-vault>"
   export DAWAM_EXPECT_MIN_COMPANIES=1
   bash scripts/restore_dawam_db.sh /path/to/dawam-backup-<timestamp>.dump.enc
   ```
4. The script automatically enforces `.sha256` + `.mac` authentication before decryption, restores with `--exit-on-error`, and asserts `authenticated` vs `anon` grants, `private` schema denial, `employee_secrets` RLS/zero policies, >= 26 public base tables, minimum record counts, and active cross-tenant RLS isolation.
5. Complete the drill by verifying GoTrue `/health` = 200 and login with a dedicated test identity against the restored database, confirming latest punch/closure records, and recording measured RPO (≤ 24h) and RTO (≤ 8h).

## 5. Automated Regression Suite
Run `bash scripts/test_backup_restore.sh` (also executed in GitHub Actions CI on every PR) to verify all backup/upload/remote-verification failures, integrity/key refusals, target-database safety refusals, happy-path restore, and post-restore privilege assertions.
