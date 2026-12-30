# Dawam Deployment, Migration, Signing & Rollback Runbook

## 1. Release Identity & Compatibility

| Field | Value |
|---|---|
| Android `applicationId` / `namespace` | `com.dawam.dawam` |
| Current Production Release Version | `1.0.0+3` (`fcb413e515e3ff9dd23eb4cee7c071c93a510dfb` on `main`; historical pre-cutover RCs were `1.0.0+1`/`1.0.0+2`) |
| Android SDK | `minSdk=24`, `targetSdk=36` |
| Deep Links | `dawam://auth/callback`, `dawam://auth/recovery`, `dawam://branch` (strictly separated) |
| Production Supabase Project | `kchpjxxrixxsbiaueojt` (`eu-west-3`, migrations `001`–`033` applied, `prepare-punch` & `record-punch` v2 active). Local candidate migrations `034`–`041` are not applied to cloud in this assignment. Uniform projects are strictly out of scope |
| Public Website & Privacy Policy | `https://dawam.minaromany.online/` & `https://dawam.minaromany.online/privacy` (dedicated Cloudflare Pages project `dawam-site`, separate from portfolio) |

## 2. Database Migration Strategy (Forward-Only)

- Never reset the working or production database, and never rewrite or edit already-applied migrations.
- **Cloud baseline**: On Dawam cloud (`kchpjxxrixxsbiaueojt`), migration `030` was applied as version `20261225235943` (`closed_month_guard`), matching local `supabase/migrations/202612240030_closed_month_guard.sql`.
- **Required forward migrations in strict order before deploying the updated Edge Functions and APK**:
  1. `supabase/migrations/202612240031_complete_punch_receipt.sql`:
     - Adds `public.punches.branch_name text` (`IF NOT EXISTS`) and backfills historical rows from `public.branches`.
     - Creates `private.build_punch_receipt(...)` returning unified receipt fields (`branch_name` included) with legacy `NULL` fallback.
     - Updates `employee_prepare_punch`, `employee_record_punch`, and `employee_recover_punch` while keeping `EXECUTE` restricted to `service_role`.
  2. `supabase/migrations/202612240032_branch_verification_radius.sql`:
     - Adds `public.branches.verification_radius_m integer NOT NULL DEFAULT 50 CHECK (verification_radius_m > 0)` and `public.policy_versions.verification_radius_m integer NOT NULL DEFAULT 50 CHECK (verification_radius_m > 0)`.
     - Adds `private.parse_verification_radius(...)` supporting Western and Arabic-Indic digits while rejecting blank, zero, negative, non-integer, and overflow values.
     - Updates `manage_organization`, `control_session`, `employee_prepare_punch`, and `employee_record_punch` so each branch's effective `verification_radius_m` is snapshotted atomically on active policy revisions and returned as `allowed_radius_m` (never leaking branch coordinates).
  3. `supabase/migrations/202612240033_branch_radius_version_guard.sql`:
     - Hardens `public.manage_organization` branch updates so any update specifying `verification_radius_m` requires an explicit `p_expected_version` (`version_required` on `NULL`, `version_conflict` on mismatch), preventing stale/unloaded clients from silently resetting a custom radius to `50`.
     - Preserves backward compatibility for legacy updates that omit `verification_radius_m` (keeping the saved radius intact).
  4. `supabase/migrations/202612240034_audit_phase1_correctness.sql` through `202612240042_audit_schedule_employee_scope.sql`:
     - Mission coverage, import branch binding, Cairo-effective assignments, CSV `HH:MM` durations, reopen revision binding, alert details, bulk exceptions/schedules, employee punch history, session end validation, GPS accuracy 25 m, cooldown `retry_after_s`, a server-side import default branch, closed-month protection when applying due transfers, independent server validation of schedule and dated-override scope, rejection of blank employee or branch identifiers, and employee schedule rows stored after resolving the assigned branch.
     - Apply only after merge and an explicit later cloud migrate authorization. Do not reset cloud data.
- **Client compatibility guard**: Before mutating a company/branch on an un-upgraded (`030`/`031`) backend, `SupabaseOrganizationRepository` probes `public.branches.verification_radius_m` (`SQLSTATE 42703` fails closed with localized `backend_upgrade_required` before any write) and refuses any `manage_organization` response that omits or mismatches `verification_radius_m`.
- Verify locally before any cloud push using `bash scripts/verify_migrations_upgrade.sh` (runs clean `001..latest` replay plus `030/031/032/033 -> latest` upgrades on isolated scratch databases, including `42703` legacy probe and `version_required` guard assertions).

## 3. Edge Function Deployment

Deploy reviewed functions **after** migrations `031`, `032`, and `033` are applied:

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

1. **APK rollback**: Keep the prior verified signed APK and SHA-256 checksum; do not overwrite Git tags or GitHub Releases. Publish a new patch version (`versionCode` incremented) if a defect is discovered.
2. **Edge Function rollback**: Redeploy the previous git commit's `supabase/functions/prepare-punch` and `record-punch` versions; migrations `031`–`033` remain backward-compatible because pre-existing response keys remain present alongside `branch_name`, `receipt`, and `allowed_radius_m`, and legacy branch updates omitting `verification_radius_m` continue to work.
3. **Database rollback**: Stop the rollout if data integrity is at risk. Keep applied migrations intact and use a reviewed forward correction (never destructive `DROP COLUMN`). Rely on Supabase-managed backups if platform recovery is required, and verify RLS, Auth, recent punches, and closure history before resuming traffic.

## 7. First-Day Post-Launch Monitoring Checklist (T35 / Q47)

Run low-impact redacted checks at **T+0 (launch)**, **T+1h**, and **T+24h**:
- Auth failures and unexpected lockout spikes (Supabase Auth logs).
- Edge Function `prepare-punch` / `record-punch` 5xx rate, latency, and `unknown_outcome` counts.
- Duplicate punch invariant check (`SELECT count(*) FROM public.punches GROUP BY company_id, attempt_id HAVING count(*) > 1` must return 0).
- `cron.job_run_details` for `dawam-recover-due-work` healthy executions.
- Database storage and quota headroom. Confirm error monitoring contains only error codes and timestamps — never employee codes, PINs, emails, QR tokens, or coordinates (`Q47`).
