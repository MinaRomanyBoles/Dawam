# Dawam Deployment, Migration, Signing & Rollback Runbook

## 1. Release Identity & Compatibility

| Field | Value |
|---|---|
| Android `applicationId` / `namespace` | `com.dawam.dawam` |
| Initial Version | `1.0.0+1` (`versionName=1.0.0`, `versionCode=1`) |
| Android SDK | `minSdk=24`, `targetSdk=36` |
| Deep Links | `dawam://auth/callback`, `dawam://auth/recovery`, `dawam://branch` (strictly separated) |
| Production Supabase Project | `kchpjxxrixxsbiaueojt` (`eu-west-3`) — Uniform projects are strictly out of scope |

## 2. Database Migration Strategy (Forward-Only)

- Never reset the working or production database, and never rewrite applied migration history.
- **Migration identity note**: On the Dawam cloud project (`kchpjxxrixxsbiaueojt`), migration `030` was applied via MCP as version `20261225235943` (`closed_month_guard`), matching local `supabase/migrations/202612240030_closed_month_guard.sql`.
- Pending forward migration for release candidate:
  - `supabase/migrations/202612240031_complete_punch_receipt.sql`:
    - Adds `public.punches.branch_name text` (`IF NOT EXISTS`) and backfills historical rows from `public.branches`.
    - Creates `private.build_punch_receipt(...)` returning unified receipt fields (`branch_name` included) with legacy `NULL` fallback.
    - Updates `employee_prepare_punch`, `employee_record_punch`, and `employee_recover_punch` (including fixing ambiguous `attempt_id` in replay) and keeps `EXECUTE` restricted to `service_role`.
- Verify locally before any cloud push using `bash scripts/verify_migrations_upgrade.sh` (runs both clean 001..031 replay and 030→031 upgrade on isolated scratch databases).

## 3. Edge Function Deployment

Deploy reviewed functions after migration `031` is applied:

```bash
supabase functions deploy prepare-punch --project-ref kchpjxxrixxsbiaueojt --no-verify-jwt
supabase functions deploy record-punch --project-ref kchpjxxrixxsbiaueojt --no-verify-jwt
```

Both functions run without a manager JWT (employee path) and rely strictly on server-side `SUPABASE_URL` and `SUPABASE_SERVICE_ROLE_KEY` managed by Supabase runtime.

## 4. Scheduled Recovery Job Verification

Confirm `dawam-recover-due-work` exists once in `cron.job`, runs `SELECT private.recover_due_work_job()`, catches missed shifts/alerts/transfers, and **never** refreshes historical reports automatically.

## 5. Release Signing & Private Build Config

- Debug signing fallback is disabled in `android/app/build.gradle.kts`. Release tasks fail immediately unless signing inputs exist.
- Store the upload/release keystore **outside Git** with an encrypted offline recovery copy under owner custody.
- Provide `android/key.properties` (gitignored; see `android/key.properties.example`) or environment variables (`DAWAM_KEYSTORE_PATH`, `DAWAM_KEYSTORE_PASSWORD`, `DAWAM_KEY_ALIAS`, `DAWAM_KEY_PASSWORD`).
- Provide a private external JSON client config file (`$prodConfig`, outside Git) containing **only** public client values:
  - `SUPABASE_URL` (HTTPS Dawam cloud URL)
  - `SUPABASE_ANON_KEY` (publishable/anon key only)
  - `GOOGLE_AUTH_ENABLED` (`true` only after Google Web OAuth is configured and verified)
- Never embed service role keys, OAuth client secrets, SMTP credentials, or local endpoints in an APK.

## 6. Safe Rollback Procedure

1. **APK rollback**: Keep the prior verified signed APK and SHA-256 checksum; do not overwrite Git tags or GitHub Releases. Publish a new patch version (`1.0.1+2`) if a defect is discovered.
2. **Edge Function rollback**: Redeploy the previous git commit's `supabase/functions/prepare-punch` and `record-punch` versions; migration `031` is backward-compatible because all pre-existing response keys remain present alongside `branch_name` and `receipt`.
3. **Database rollback**: Prefer forward compensating migrations over destructive `DROP COLUMN`. In a catastrophic failure, restore from the latest verified encrypted backup into a clean recovery instance per `docs/operations/backup-restore-runbook.md` and switch traffic only after verifying RLS, Auth login, and closure history.

## 7. First-Day Post-Launch Monitoring Checklist

Run low-impact redacted checks at **T+0 (launch)**, **T+1h**, and **T+24h**:
- Auth failures and unexpected lockout spikes (Supabase Auth logs).
- Edge Function `prepare-punch` / `record-punch` 5xx rate, latency, and `unknown_outcome` counts.
- Duplicate punch invariant check (`SELECT count(*) FROM public.punches GROUP BY company_id, attempt_id HAVING count(*) > 1` must return 0).
- `cron.job_run_details` for `dawam-recover-due-work` healthy executions.
- Database storage/quota headroom and first scheduled encrypted backup completion + SHA-256 integrity verification.
