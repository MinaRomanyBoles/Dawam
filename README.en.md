<p align="center">
  <img src="docs/screenshots/dawam-icon.svg" alt="Dawam App Icon" width="88" height="88" />
</p>

<h1 align="center">Dawam · Online Android Attendance & Check-Out</h1>

<p align="center">
  <strong>Bilingual (Arabic RTL / English LTR) Aurora Glass Android attendance app built with Flutter & Supabase.</strong>
</p>

<p align="center">
  <a href="https://github.com/MinaRomanyBoles/Dawam/actions/workflows/ci.yml">
    <img src="https://github.com/MinaRomanyBoles/Dawam/actions/workflows/ci.yml/badge.svg?branch=main" alt="GitHub Actions CI Status" />
  </a>
  <img src="https://img.shields.io/badge/Android-1.0.0%2B3%20(minSdk%2024%20%7C%20targetSdk%2036)-4F46E5" alt="Android 1.0.0+3" />
  <img src="https://img.shields.io/badge/Flutter-3.44.4%20%7C%20Dart%203.12.2-02569B" alt="Flutter 3.44.4" />
  <img src="https://img.shields.io/badge/Supabase-PG%2017%20%2B%20RLS%20%2B%20Edge%20Functions-10B981" alt="Supabase PostgreSQL 17 & RLS" />
</p>

<p align="center">
  <a href="README.md"><strong>النسخة العربية (README.md)</strong></a> ·
  <a href="https://dawam.minaromany.online/?lang=en">Website</a> ·
  <a href="https://dawam.minaromany.online/privacy?lang=en">Privacy Policy</a> ·
  <a href="https://github.com/MinaRomanyBoles/Dawam/releases">GitHub Releases (private draft until published)</a> ·
  <a href="docs/guides/manager-guide-en.md">Manager Guide</a> ·
  <a href="docs/guides/employee-guide-en.md">Employee Guide</a>
</p>

---

## Overview

**Dawam** is an online-only **Android** attendance and check-out system (`com.dawam.dawam` · current verified production build `1.0.0+3` from commit `fcb413e`). It separates the **Manager Path** (multi-company administration, branches, employees, schedules, reviews, reporting, and branch monthly closure) from the **Employee Path** (fast check-in/check-out using only a globally unique Employee Code and server-hashed PIN — no employee email account required).

- **Server-Time Authority (`Africa/Cairo`)**: All punches, overnight shifts crossing midnight, and Cairo DST transitions are evaluated server-side.
- **Per-Branch Verification Controls**: Independent **QR** sessions (with instant rotation and `dawam://branch?token=...` deep links) and **on-demand foreground GPS** with a configurable per-branch radius (`50 m` default or any positive whole meter, with one-tap reset to `50 m`).
- **Complete Receipt & Safe Recovery**: Preserves historical `branch_name` on every punch and supports anonymous receipt recovery (`T15`) when connectivity drops after commit without creating duplicates.
- **Strict Tenant Isolation & Security**: Row Level Security (RLS) enabled on `26/26` public tables, `0` public RPCs executable by `anon`, salted PIN hashes isolated in `employee_secrets`, and immediate manager session locking whenever the app leaves the foreground (`Q16`).
- **Explicit Scope Boundary**: Dawam tracks **attendance and working time only** — it **does not include payroll, salaries, deductions, or financial calculations**, does not support offline punching, and never collects background GPS location.

---

## Authentic Android Screenshot Gallery

Every image below was captured directly from the running `DawamApp` (Aurora Glass light theme; no dark theme is currently shipped) on Android against an isolated local Supabase instance using synthetic fixtures — zero live QR tokens, zero credentials, and zero private data.

| Welcome (Arabic RTL) | Manager Sign-In + Google (EN LTR) | Manager Dashboard (Arabic RTL) |
| :---: | :---: | :---: |
| <img src="docs/screenshots/01-welcome-ar.png" alt="Dawam Arabic welcome screen showing attendance, QR scan, and manager sign-in actions" width="240" /> | <img src="docs/screenshots/02-manager-sign-in-en.png" alt="Dawam English manager sign-in screen with email/password and Continue with Google" width="240" /> | <img src="docs/screenshots/03-dashboard-ar.png" alt="Dawam Arabic manager dashboard showing present, absent, incomplete, and review counts" width="240" /> |

| Branch GPS Radius Settings (AR) | Employees Directory (EN LTR) | Branch Session Controls (AR) |
| :---: | :---: | :---: |
| <img src="docs/screenshots/04-branch-radius-ar.png" alt="Edit branch screen showing custom 75m GPS verification radius and reset to 50m action" width="240" /> | <img src="docs/screenshots/05-employees-en.png" alt="English employees directory with search, branch filter, add, and bulk import actions" width="240" /> | <img src="docs/screenshots/06-branch-session-ar.png" alt="Branch session screen showing QR/GPS toggles and 75m effective radius without a live QR" width="240" /> |

| Employee Check-In / Out (AR) | Verified Punch Receipt (AR) | Outside-Range Feedback S03 (EN) |
| :---: | :---: | :---: |
| <img src="docs/screenshots/07-employee-punch-ar.png" alt="Arabic employee attendance submission screen with employee code and PIN inputs" width="240" /> | <img src="docs/screenshots/08-punch-receipt-ar.png" alt="Complete verified punch receipt showing Cairo server time and historical branch name" width="240" /> | <img src="docs/screenshots/09-outside-range-en.png" alt="S03 outside-range rejection screen displaying measured distance and branch allowed radius without coordinates" width="240" /> |

| Reports, Overtime & CSV Export (AR) | Branch Month Closure (EN LTR) | |
| :---: | :---: | :---: |
| <img src="docs/screenshots/10-reports-ar.png" alt="Arabic report results showing pre-shift and post-shift overtime totals and CSV export" width="240" /> | <img src="docs/screenshots/11-month-closure-en.png" alt="English branch month closure screen displaying server-side blocker checklist" width="240" /> | |

---

## Core Features & Rules

### Manager Path
- **Authentication & Immediate Lock (`Q15`, `Q16`)**: Email sign-up, confirmation, and password recovery via Resend SMTP (`noreply@dawam.minaromany.online`), **Google Sign-In** via system browser PKCE (basic identity scopes `openid`, `email`, `profile` only), and immediate background lock (including system file pickers) unlocked via device biometrics/PIN (`local_auth`) or re-authentication.
- **Organizations, Branches & Radius**: Multi-company manager support with strict tenant isolation and stale-response cancellation on switch (`T02`), plus per-branch GPS coordinates and editable `verification_radius_m` guarded by optimistic locking (`033` — `version_required`/`version_conflict`).
- **Employees & Atomic Import**: Up to 100 active employees per company, atomic **CSV / Excel** import with row-level preview errors (all-or-nothing commit), one-time 6-digit random PIN display, and dated assignment transitions (transfer, end of service, rehire) preserving historical punches.
- **Schedules, Shifts & Exceptions**: Precedence chain (day exception → employee → branch → company), overnight shift attribution to start workday, Cairo DST handling (`T19`, `T20`), and conflict-checked leave, holiday, exemption, and mission records blocked against closed months.
- **Reviews, Reports & Closure**: Dashboard and Alerts recovered automatically by `pg_cron` (`dawam-recover-due-work`) without auto-refreshing reports; audited manual corrections preserving original records and Cairo timestamps; explicit-refresh reports (**Daily**, **Movements**, **Summary**) with matching UTF-8 **CSV Export**; and per-branch monthly closure/reopen with server blocker details.

### Employee Path
- **No Email Account Needed**: Punch with Employee Code + PIN, or pre-select the branch via `dawam://branch?token=...` (never auto-submits and never opens manager screens).
- **Server-Enforced Guards**: Separate 5-minute success cooldown and failed-attempt backoff, unrounded `≤ R` vs `> R` distance checks on the server using the branch's `verification_radius_m` without exposing branch coordinates, and automatic `policy_changed` handling if a manager edits radius mid-attempt.
- **Android Permissions & Privacy**: `INTERNET`, `ACCESS_NETWORK_STATE`, runtime `CAMERA` (only when scanning QR), runtime foreground `ACCESS_FINE_LOCATION` / `ACCESS_COARSE_LOCATION` (one-shot during location-enabled punches, zero background location), and `USE_BIOMETRIC`; release manifest enforces `allowBackup="false"` and `usesCleartextTraffic="false"`.

---

## Architecture

```mermaid
flowchart LR
  subgraph Android["Android App · Flutter (com.dawam.dawam)"]
    UI["Aurora Glass UI (AR RTL / EN LTR)<br/>GoRouter + flutter_bloc"]
    DI["GetIt DI + LocalAuth Lock (Q16)<br/>MobileScanner + Geolocator + SAF"]
    UI --> DI
  end

  subgraph Supabase["Supabase Cloud (PostgreSQL 17)"]
    Auth["Supabase Auth<br/>Email (Resend SMTP) + Google PKCE"]
    RPC["Manager RPCs<br/>SECURITY DEFINER + Company RLS"]
    Edge["Edge Functions (verify_jwt=false)<br/>prepare-punch · record-punch"]
    DB[("PostgreSQL 17 (001–033)<br/>26 Tables · 100% RLS<br/>employee_secrets · punches")]
    Cron["pg_cron (* * * * *)<br/>dawam-recover-due-work"]

    Auth --> RPC
    RPC --> DB
    Edge --> DB
    Cron --> DB
  end

  DI -- "JWT + HTTPS" --> Auth
  DI -- "Manager Operations" --> RPC
  DI -- "Employee Attendance / Recovery" --> Edge
```

### Feature-Based Folder Map

```text
lib/
├── core/                  # Aurora Glass theme, l10n, GoRouter, GetIt DI, networking & FailClosed
└── features/
    ├── alerts/            # Operational alerts center & resolution tracking
    ├── attendance/        # Employee punch flow, prepare/record/recover (T15), QR, GPS, receipt & S03
    ├── auth/              # Manager auth (Email/Google PKCE), recovery & background lock (Q16)
    ├── dashboard/         # Live operational dashboard & daily attendance counters
    ├── employees/         # Employee CRUD, PIN reset, dated assignments & atomic CSV/Excel import
    ├── organizations/     # Companies, branches, departments, verification_radius_m & compat guard
    ├── periods/           # Per-branch month closure, server blockers & audited reopen
    ├── reports/           # Explicit-refresh reports (daily/movements/summary) & UTF-8 CSV export
    ├── reviews/           # Missing-punch reviews, lateness decisions & Cairo manual corrections
    ├── schedules/         # Weekly schedules, overnight shifts, leave, holidays, exemptions & missions
    ├── sessions/          # Branch sessions, QR issuance/rotation & QR/GPS policy toggles
    └── settings/          # Persisted AR/EN locale switcher, session info & sign-out
supabase/
├── migrations/            # Production `001`–`033` · unmerged local candidate through `041`
├── functions/             # prepare-punch, record-punch & contract/privacy tests
└── tests/                 # 32 pgTAP suites on the local candidate (551 assertions) · previously documented production 28/504
site/                      # Static bilingual website & privacy policy (Cloudflare Pages: dawam-site)
```

---

## Team Clone and Continue Development

Any teammate can clone `main` and start immediately:

```powershell
git clone --branch main https://github.com/MinaRomanyBoles/Dawam.git
cd Dawam
```

Then follow the local setup section below. Copy `.env.example` to an untracked `.env` and fill it with public local client values only. Never commit service-role keys, signing material, or real environment files.

The signed production package `1.0.0+3` currently exists as a private draft release and is not a public download. Do not treat the Releases page as a public install link until the draft is published.

## Local Development, Testing & Release Builds

### Prerequisites
- **Flutter `3.44.4`** / **Dart `3.12.2`**, **Java 17**, and **Android SDK (`minSdk 24`, `targetSdk 36`)**
- **Node.js `24+`**, **Docker**, and **Supabase CLI** for local stack, pgTAP, and Edge Function tests

### 1. Setup, Code Generation & Local Supabase

```powershell
flutter pub get
flutter gen-l10n
dart run build_runner build --delete-conflicting-outputs
npx supabase start
```

> Never commit service-role keys, OAuth secrets, SMTP credentials, or keystores. Pass only public client config via an ignored local `.env` or external `--dart-define-from-file` JSON:
>
> ```json
> {
>   "SUPABASE_URL": "http://127.0.0.1:54321",
>   "SUPABASE_ANON_KEY": "<local-or-publishable-anon-key>",
>   "GOOGLE_AUTH_ENABLED": false
> }
> ```
>
> For Android device/emulator testing against local Supabase, forward port `54321`:
> `adb reverse tcp:54321 tcp:54321` (and run `adb reverse --remove-all` before testing the cloud APK).

### 2. Verification Suite (Mirrors GitHub Actions CI)

| Check | Command | Verified Result |
|---|---|---|
| Formatting | `dart format --output=none --set-exit-if-changed lib test integration_test` | 0 diffs (`178` files) |
| Static Analysis | `flutter analyze` | `No issues found` |
| Flutter Tests | `flutter test` | **254/254 PASS** on the unmerged branch candidate |
| Edge Function Tests | `node --test supabase/functions/punch_receipt.test.ts` | **8/8 PASS** |
| Database Tests (pgTAP) | `npx supabase test db` | **32 files · 551/551 PASS** on the local candidate |
| Migration Replay & Upgrades (`001..041`, `030/031/032/033 → latest`) | `bash scripts/verify_migrations_upgrade.sh` | **5 isolated DBs PASS** · cloud remains `001`–`033` |

### 3. Signed Release APK Build

Debug signing fallback is explicitly disabled in `android/app/build.gradle.kts`. Release builds fail closed unless signing credentials are supplied outside Git via `android/key.properties` (see [android/key.properties.example](android/key.properties.example)) or `DAWAM_KEYSTORE_*` environment variables.

```powershell
flutter build apk --release --dart-define-from-file="<path-outside-git>\dawam-prod-client.json"
```

### 4. Troubleshooting
- **`Dawam release signing is not configured`**: Provide `android/key.properties` outside Git; release tasks never fall back to debug signing.
- **Emulator/device cannot reach local Supabase**: Run `adb reverse tcp:54321 tcp:54321`, and clear it with `adb reverse --remove-all` when testing against Cloud.
- **`backend_upgrade_required` on branch save**: Apply migrations `031` → `032` → `033` before running the updated client. The 01–17 candidate also needs forward migrations `034`–`041` after an authorized merge; they are not applied to cloud in this assignment.

---

## Documentation Index

| Area | Links |
|---|---|
| Product & Rules | [SRS](docs/01-Product/SRS.md) · [Decisions](docs/01-Product/Decisions.md) · [Time Rules](docs/01-Product/Time-Rules.md) |
| Architecture & Data | [System Architecture](docs/02-Architecture/System-Architecture.md) · [Folder Structure](docs/02-Architecture/Folder-Structure.md) · [API Contracts](docs/02-Architecture/Contracts.md) · [Database Design](docs/03-Database/Database-Design.md) · [ERD](docs/03-Database/ERD.md) · [Access & RLS](docs/03-Database/Access.md) · [UML Diagrams](docs/04-UML/UML.md) |
| Design & Delivery | [Screen Map](docs/05-Design/Screen-Map.md) · [Aurora Glass](docs/05-Design/Aurora-Glass.md) · [Acceptance Matrix (36 cases)](docs/06-Delivery/Acceptance.md) · [Verification Results](docs/local/verification.md) · [Readiness](docs/06-Delivery/Readiness.md) · [Remaining Tasks](TODO.md) |
| Operations & Privacy | [Deployment & Rollback](docs/operations/deployment-and-rollback.md) · [Auth, Google OAuth & SMTP](docs/operations/auth-smtp-google.md) · [Privacy, Permissions & Support](docs/operations/privacy-and-support.md) · [Public Website](https://dawam.minaromany.online/?lang=en) · [Public Privacy Policy](https://dawam.minaromany.online/privacy?lang=en) |
| User Guides | [Manager Guide (EN)](docs/guides/manager-guide-en.md) · [دليل المدير (AR)](docs/guides/manager-guide-ar.md) · [Employee Guide (EN)](docs/guides/employee-guide-en.md) · [دليل الموظف (AR)](docs/guides/employee-guide-ar.md) |
| Local Setup | [Local Supabase](docs/local/supabase.md) · [Local Google Auth](docs/local/google-auth.md) |

---

> **Support & Contact**: For manager technical support or privacy inquiries, contact `minaromanyofficial@gmail.com`. No open-source license file has been added to this repository yet; all rights remain reserved by the repository owner unless an explicit license is added.
