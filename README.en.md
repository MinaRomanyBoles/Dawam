<p align="center">
  <img src="docs/screenshots/dawam-icon.svg" alt="Dawam app icon" width="88" height="88" />
</p>

<h1 align="center">Dawam · Attendance Management for Multi-Branch Teams</h1>

<p align="center">
  <strong>A bilingual Android app for employee check-in, check-out, and working-time review, built with Flutter and Supabase. Arabic RTL and English LTR.</strong>
</p>

<p align="center">
  <a href="https://github.com/MinaRomanyBoles/Dawam/actions/workflows/ci.yml">
    <img src="https://github.com/MinaRomanyBoles/Dawam/actions/workflows/ci.yml/badge.svg?branch=main" alt="GitHub Actions CI status" />
  </a>
  <img src="https://img.shields.io/badge/Android-1.0.0%2B3-4F46E5" alt="Android app version 1.0.0+3" />
  <img src="https://img.shields.io/badge/Flutter-3.44.4-02569B" alt="Flutter 3.44.4" />
  <img src="https://img.shields.io/badge/Supabase-PostgreSQL%2017-3ECF8E" alt="Supabase PostgreSQL 17" />
</p>

<p align="center">
  <a href="README.md"><strong>النسخة العربية</strong></a> ·
  <a href="https://dawam.minaromany.online/?lang=en">Website</a> ·
  <a href="https://dawam.minaromany.online/privacy?lang=en">Privacy Policy</a> ·
  <a href="docs/guides/manager-guide-en.md">Manager Guide</a> ·
  <a href="docs/guides/employee-guide-en.md">Employee Guide</a> ·
  <a href="https://github.com/MinaRomanyBoles/Dawam/actions/workflows/ci.yml">CI workflow</a>
</p>

---

## Quick index

- [What is Dawam?](#what-is-dawam)
- [App screenshots](#screenshots-from-the-running-app)
- [Manager and employee journeys](#user-journeys)
- [Features and operating rules](#features-and-operating-rules)
- [Architecture and project structure](#architecture-and-project-structure)
- [Privacy and product boundaries](#privacy-and-product-boundaries)
- [Local development](#local-development)
- [Tests and current status](#tests-and-current-status)
- [Troubleshooting](#common-troubleshooting)
- [Documentation and contributions](#documentation-and-contributions)

## What is Dawam?

**Dawam** is an online-only Android application for attendance, check-out, and working-time calculations. One app provides two separate journeys:

- **Manager:** manages companies, branches, employees, schedules, branch sessions, reviews, reports, and each branch's monthly closure.
- **Employee:** records check-in or check-out using an Employee Code and PIN, without creating an email account or accessing manager screens.

The app supports Arabic and English. Cairo time is used for displaying and attributing workdays, while event instants are stored in UTC. The server is authoritative for accepting punches and calculating attendance.

| Item | Current configuration |
|---|---|
| Platform | Android only in the first release |
| Application ID | <code>com.dawam.dawam</code> |
| Verified production build | <code>1.0.0+3</code> · <code>minSdk 24</code> · <code>targetSdk 36</code> |
| UI | Arabic RTL and English LTR · Aurora Glass light theme |
| Core stack | Flutter · Dart · Supabase · PostgreSQL 17 |
| Target capacity | Up to 100 active employees per company |
| Connectivity | Required for app use and punch submission |
| Product scope | Attendance and working time; no payroll or financial calculations |

> **Distribution status:** The signed <code>1.0.0+3</code> package is attached to an unpublished GitHub Draft Release. There is currently no public APK download. Do not treat the Releases page as an installation link until the release is formally published.

## Screenshots from the running app

The images below were captured from the Flutter Android app using synthetic test data. Each image links to its original repository file. Captions identify the language and direction actually shown in the screenshot. No translated replacement screenshots have been fabricated.

### Getting started and manager sign-in

<p align="center">
  <a href="docs/screenshots/01-welcome-ar.png"><img src="docs/screenshots/01-welcome-ar.png" width="190" alt="Dawam welcome screen in Arabic RTL" /></a>
  <a href="docs/screenshots/02-manager-sign-in-en.png"><img src="docs/screenshots/02-manager-sign-in-en.png" width="190" alt="Manager sign-in screen in English LTR" /></a>
</p>

- **01 · Welcome — Arabic RTL:** choose attendance, scan a branch QR code, or open manager sign-in.
- **02 · Manager sign-in — English LTR:** email/password, Google option, and manager account creation.

### Company, branch, and employee management

<p align="center">
  <a href="docs/screenshots/03-dashboard-ar.png"><img src="docs/screenshots/03-dashboard-ar.png" width="180" alt="Manager dashboard in Arabic RTL" /></a>
  <a href="docs/screenshots/04-branch-radius-ar.png"><img src="docs/screenshots/04-branch-radius-ar.png" width="180" alt="Branch details and GPS radius settings in Arabic RTL" /></a>
  <a href="docs/screenshots/05-employees-en.png"><img src="docs/screenshots/05-employees-en.png" width="180" alt="Employees directory in English LTR" /></a>
</p>

- **03 · Manager dashboard — Arabic RTL:** present, absent, incomplete, review, and recent activity.
- **04 · Branch settings — Arabic RTL:** branch coordinates, verification radius in meters, and reset to 50 m.
- **05 · Employees — English LTR:** employee directory, search, add, and import actions.

### Branch sessions, punch submission, and receipt

<p align="center">
  <a href="docs/screenshots/06-branch-session-ar.png"><img src="docs/screenshots/06-branch-session-ar.png" width="180" alt="Branch session settings in Arabic RTL" /></a>
  <a href="docs/screenshots/07-employee-punch-ar.png"><img src="docs/screenshots/07-employee-punch-ar.png" width="180" alt="Employee check-in and check-out form in Arabic RTL" /></a>
  <a href="docs/screenshots/08-punch-receipt-ar.png"><img src="docs/screenshots/08-punch-receipt-ar.png" width="180" alt="Verified attendance receipt in Arabic RTL" /></a>
</p>

- **06 · Branch session — Arabic RTL:** start a session and configure QR/GPS requirements.
- **07 · Employee punch — Arabic RTL:** choose check-in or check-out and enter Employee Code and PIN.
- **08 · Punch receipt — Arabic RTL:** confirmed action, server time, and branch name.

### Exceptions, reports, and monthly closure

<p align="center">
  <a href="docs/screenshots/09-outside-range-en.png"><img src="docs/screenshots/09-outside-range-en.png" width="180" alt="Outside-branch-range rejection in English LTR" /></a>
  <a href="docs/screenshots/10-reports-ar.png"><img src="docs/screenshots/10-reports-ar.png" width="180" alt="Attendance report results in Arabic RTL" /></a>
  <a href="docs/screenshots/11-month-closure-en.png"><img src="docs/screenshots/11-month-closure-en.png" width="180" alt="Branch month closure screen in English LTR" /></a>
</p>

- **09 · Outside branch range — English LTR:** measured distance and allowed radius without revealing branch coordinates.
- **10 · Reports — Arabic RTL:** working time, lateness, gaps, overtime, and CSV export.
- **11 · Month closure — English LTR:** selected month and server-provided closure blockers.

## User journeys

### Manager journey

1. The manager signs up with a confirmed email address or uses Google when the provider is enabled. One account can manage multiple isolated companies.
2. The manager creates a company, adds branches and optional departments, and configures each branch's coordinates and verification radius.
3. Employees are added individually or imported from CSV/Excel after reviewing row errors and duplicates. A partial batch is never committed.
4. Weekly schedules, shifts, and dated exceptions such as leave, holidays, exemptions, and missions are configured.
5. The manager starts a branch session and independently selects whether QR, GPS, or both are required. A branch QR code can be shared when needed.
6. Alerts and incomplete punches are reviewed. Manual record corrections require a documented reason.
7. Reports are explicitly refreshed and may be exported to CSV. Each branch month can be closed after all blockers are resolved.

The manager interface locks immediately when the app moves to the background, including when the Android file picker opens. The manager resumes through supported device authentication or by signing in again.

### Employee journey

1. The employee opens **Record attendance**, or follows a branch link sent by the manager. The link pre-selects a branch; it never submits a punch automatically.
2. The employee chooses **Check in (IN)** or **Check out (OUT)** and enters an Employee Code and six-digit PIN.
3. The employee scans the branch QR code when the branch session requires it.
4. The employee grants one-time foreground GPS access when the branch policy requires location verification.
5. The app shows success only after the server confirms the write. The receipt includes the action, Cairo time, and historical branch name.
6. When connectivity drops and the outcome is uncertain, the employee must not blindly submit another punch. Reconnect and use **Verify result** to recover the original receipt for the same request ID.

Employees do not need an email account or a manager password. The manager provides the PIN at creation or reset; the new PIN is shown once only.

## Features and operating rules

| Goal | What Dawam provides |
|---|---|
| Manager account | Email registration, confirmation, password recovery, and optional Google OAuth through system-browser PKCE |
| Company isolation | Separate company data scope with server-side ownership checks and RLS policies |
| Employees | Globally unique Employee Code, random six-digit PIN, up to 100 active employees per company |
| Data import | CSV/Excel preview with row errors and duplicates, followed by an all-or-nothing commit |
| Employment history | Dated transfer, end-of-service, and rehire operations that preserve historical punches |
| Shifts | Company, branch, or employee schedules with dated-exception precedence and overnight shifts |
| Sessions | One active session per branch, continuous or time-limited, with manual stop and automatic expiry states |
| QR and GPS | Independent per-session requirements, QR rotation, and immediate invalidation of the previous token |
| Reviews | Missing check-in/out detection, lateness decisions, and documented manual corrections |
| Reports | Daily, Movements, and Summary; calculations run only after an explicit refresh |
| Export | UTF-8 CSV matching the displayed report run and its filters |
| Monthly closure | Separate closure per branch, server blocker list, and audited reopen with a reason and revision |

### Rules that matter in daily operation

- **GPS radius:** A manager sets a positive whole-number radius for each branch; the default is 50 m and can be reset to 50 m. The server compares the unrounded distance with the branch limit: <code>≤ R</code> is accepted and <code>> R</code> is rejected. A location reading must be no older than 60 seconds; weak readings are retried. The branch radius is not the same as GPS device accuracy.
- **Successful-punch cooldown:** A new punch is blocked until five full minutes have passed since the last successful movement, whether it was check-in or check-out. This is separate from the progressive delay and fixed wait applied to failed verification attempts.
- **Manual stop vs. automatic expiry:** A manual session stop blocks both check-in and check-out until the session is resumed, even if an interval is open. Automatic expiry blocks new check-ins but may allow an eligible open check-out after all other checks pass.
- **Workday time:** The server uses <code>Africa/Cairo</code> and stores event instants in UTC. Overnight shifts belong to the shift's start workday. Actual elapsed UTC time is used across daylight-saving transitions.
- **Unknown outcome:** A missing network response is neither a confirmed acceptance nor a confirmed rejection. The app reuses the same request ID to recover the receipt without creating a duplicate punch.
- **Reports and closure:** Reports are refreshed manually. The last successful result and its timestamp remain visible if a later refresh fails, with an indication if the data has become stale. A branch month cannot close while shifts are unfinished, punches are incomplete, or decisions are pending.

### Verified working-time example

For a 09:00–17:00 shift, consider two recorded intervals: 09:15–12:00 and 13:00–17:30.

| Metric | Result |
|---|---:|
| Actual recorded time | 7 h 15 min |
| Time inside the shift | 6 h 45 min |
| Overtime after the shift | 30 min |
| Shift shortfall | 1 h 15 min |
| Lateness | 15 min |
| Gap inside the shift | 1 h |

Overlapping intervals are counted once. Shortfall is the uncovered time inside the shift. Overtime does not offset shortfall, and lateness, gaps, and early departure are not added again to create a second shortfall. See [Time Rules](docs/01-Product/Time-Rules.md) for other cases.

## Architecture and project structure

### System flow

~~~mermaid
flowchart LR
  subgraph Android["Android app · Flutter"]
    UI["Screens · AR RTL / EN LTR"]
    BLOC["BLoC · use-case state"]
    REPO["Repositories · Supabase Gateway"]
    UI --> BLOC --> REPO
  end

  subgraph Backend["Supabase · PostgreSQL 17"]
    AUTH["Supabase Auth"]
    MGR["Protected reads and Manager RPCs"]
    EDGE["Edge Functions: prepare-punch / record-punch"]
    TX["Atomic verification and write transaction"]
    DB[("PostgreSQL · RLS · attendance records")]
    CRON["pg_cron · dawam-recover-due-work"]
    AUTH --> MGR
    MGR --> DB
    EDGE --> TX --> DB
    CRON --> DB
  end

  REPO -->|"Manager session · JWT / HTTPS"| AUTH
  REPO -->|"Manager operations"| MGR
  REPO -->|"Employee punch attempt"| EDGE
~~~

Managers use Supabase Auth sessions; management reads and commands verify company ownership. Employees use dedicated Edge Functions and do not receive direct public access to employee or PIN tables. PostgreSQL rechecks the rules and commits punches atomically. The <code>pg_cron</code> recovery job handles due operational work without automatically recalculating historical reports.

### Stack and layers

- **Flutter / Dart:** Android app, Aurora Glass UI, and localization through <code>flutter_localizations</code>.
- **BLoC:** manages authentication, employees, attendance, reports, reviews, and other feature state.
- **GoRouter:** routing and guards based on session, connectivity, and company scope.
- **Dependency injection:** app dependencies and repositories are wired from <code>lib/app/di.dart</code>.
- **Freezed and json_serializable:** data models and transport serialization.
- **Supabase:** Auth, Edge Functions, PostgreSQL 17, RLS, and <code>pg_cron</code>.

Features are organized by capability, with <code>presentation</code>, <code>domain</code>, and <code>data</code> layers where needed. This describes the current organization; it does not imply that every screen uses every layer.

| Path | Responsibility |
|---|---|
| <code>lib/app/</code> | App setup, routing, dependencies, manager session, and company-scope coordination |
| <code>lib/core/</code> | Configuration, networking, design, localization, and time |
| <code>lib/features/</code> | <code>auth</code>, <code>organizations</code>, <code>employees</code>, <code>schedules</code>, <code>sessions</code>, <code>attendance</code>, <code>reviews</code>, <code>dashboard</code>, <code>alerts</code>, <code>reports</code>, <code>periods</code>, <code>settings</code> |
| <code>supabase/migrations/</code> | 33 forward SQL migrations, from <code>001</code> through <code>033</code> |
| <code>supabase/functions/</code> | <code>prepare-punch</code> and <code>record-punch</code> |
| <code>supabase/tests/</code> | pgTAP tests for isolation, constraints, and time rules |
| <code>test/</code> and <code>integration_test/</code> | Flutter unit, widget, integration, and device acceptance tests |
| <code>docs/</code> | Product requirements, architecture, database, design, operations, and user guides |

See [System Architecture](docs/02-Architecture/System-Architecture.md), [API Contracts](docs/02-Architecture/Contracts.md), [ERD](docs/03-Database/ERD.md), and [UML](docs/04-UML/UML.md) for the detailed references.

## Privacy and product boundaries

- Location is requested in the foreground only during a punch that requires GPS under the branch policy. The app does not request background location access.
- Branch coordinates are not exposed in employee responses or receipts. Raw GPS coordinates are not exported in CSV.
- Employee PINs are stored as salted hashes in <code>employee_secrets</code>; the client has no direct read access, and a newly issued PIN is shown only once.
- RLS isolates company data. The latest recorded verification on 29 December 2026 found RLS enabled on 26/26 public tables and zero public RPCs available to the <code>anon</code> role.
- There is no offline punch queue. Connectivity must be restored before the employee can continue.
- Payroll, wages, financial deductions, commissions, and other financial calculations are outside product scope. iOS and a web app are also outside the first release.

**Important retention disclosure:** Attendance records, revisions, audit events, and monthly closures are company operational records. Raw <code>location_evidence</code> rows and rejected <code>punch_attempts</code> are protected by RLS, but no automatic scheduled deletion job has been implemented for them and no common retention period has been adopted. Company owners should approve a retention policy before onboarding live employees. See [Privacy, Permissions & Support](docs/operations/privacy-and-support.md) and the [public privacy policy](https://dawam.minaromany.online/privacy).

## Local development

### Prerequisites

| Tool | Version or purpose |
|---|---|
| Git | Clone and version control |
| Flutter | <code>3.44.4</code> · stable channel |
| Dart | <code>3.12.2</code> |
| Java | <code>17</code> |
| Android SDK | App uses <code>minSdk 24</code> and <code>targetSdk 36</code> |
| Node.js | <code>24+</code> |
| Docker | Local Supabase stack and database tests |
| Supabase CLI | This repository uses <code>npx supabase</code> |

Install the tools from their official sources, then verify your environment:

~~~powershell
git --version
flutter --version
flutter doctor -v
java -version
node --version
docker --version
~~~

### 1. Clone the repository and prepare Flutter

~~~powershell
git clone --branch main https://github.com/MinaRomanyBoles/Dawam.git
cd Dawam

flutter pub get
flutter gen-l10n
dart run build_runner build --delete-conflicting-outputs
~~~

Run Flutter commands from the repository root. After generating localization and model files, inspect the diff before committing; CI checks for unintended generated changes.

### 2. Start local Supabase

Make sure Docker is running, then execute from the repository root:

~~~powershell
npx supabase start
npx supabase status
~~~

The project uses PostgreSQL 17 and the following local service ports:

| Service | Local port |
|---|---:|
| Supabase API / Kong | <code>54321</code> |
| PostgreSQL | <code>54322</code> |
| Supabase Studio | <code>54323</code> |

<code>npx supabase start</code> and <code>npx supabase status</code> show the local API URL and client key. Use only the local anon/publishable client key in the app. Do not copy the <code>service_role</code> key into Flutter configuration.

**Local client configuration:** The app reads values through <code>String.fromEnvironment</code>. Flutter 3.44.4 supports both a JSON object and a <code>KEY=VALUE</code> environment file with <code>--dart-define-from-file</code>. The checked-in <code>.env.example</code> is a <code>KEY=VALUE</code> template; copy it to an untracked local <code>.env</code>, then enter your real local values (the local Supabase URL and local anon/publishable client key). Never overwrite an existing <code>.env</code>: check whether it exists first, and if it does, edit it manually rather than copying over it. Git ignores <code>.env</code>. Alternatively, create an untracked JSON file if you prefer JSON:

~~~powershell
if (Test-Path .env) { throw 'Existing .env was not overwritten. Edit it manually.' }
Copy-Item .env.example .env
# Edit .env and replace the template values with your real local values.
~~~

The copied template contains <code>SUPABASE_URL</code> and <code>SUPABASE_ANON_KEY</code>. Replace both placeholders with the values printed by your local Supabase instance before running the app. Do not put production secrets or a <code>service_role</code> key in this file.

For JSON instead, create a separate untracked file such as <code>.env.json</code> with the same client keys:

- <code>SUPABASE_URL</code>: the API URL for the local Supabase instance.
- <code>SUPABASE_ANON_KEY</code>: the local public client key, not the <code>service_role</code> key.
- <code>GOOGLE_AUTH_ENABLED</code>: keep <code>false</code> for local development unless a separate Google test provider and credentials are configured outside Git.

Apply pending local migrations with:

~~~powershell
npx supabase migration up
~~~

Do not run database-reset commands against a linked or production database. This guide does not require resetting Dawam Cloud.

### 3. Serve Edge Functions locally

<code>prepare-punch</code> and <code>record-punch</code> run as Edge Functions. For local function testing, place local runtime variables in an untracked file such as <code>supabase/functions/.env</code>. Keep the local service key inside the server runtime only:

~~~bash
SUPABASE_URL=http://kong:8000
SUPABASE_SERVICE_ROLE_KEY=put_your_local_service_key_here
~~~

Then serve the functions:

~~~bash
npx supabase functions serve --env-file supabase/functions/.env
~~~

Do not use production credentials in this file, and never place the service key in Flutter client configuration or Git. Keep the local Edge Functions process running in a separate terminal while testing punches through the app.

### 4. Connect an Android emulator or device

First confirm that Android Debug Bridge can see the device:

~~~powershell
adb devices
~~~

Inside Android, <code>127.0.0.1</code> refers to the device itself, not the development computer. An emulator can use the host alias <code>10.0.2.2</code> when the Supabase API is bound to an interface reachable from the emulator. With Windows and Docker inside WSL, the API may be bound only to <code>127.0.0.1</code>; in that case, forward the port through ADB:

~~~powershell
adb reverse tcp:54321 tcp:54321
~~~

When using <code>adb reverse</code>, keep <code>SUPABASE_URL</code> in the local <code>.env</code> or JSON file as <code>http://127.0.0.1:54321</code>, then run:

~~~powershell
flutter run --dart-define-from-file=.env
~~~

When finished, remove only the port forwarding rule you created:

~~~powershell
adb reverse --remove tcp:54321
adb reverse --list
~~~

Avoid <code>adb reverse --remove-all</code> unless you intend to remove every other forwarding rule you may have created.

### 5. Tests and verification

These commands are taken from the project setup and CI workflow. Run them from the repository root after preparing the tools and services each test requires:

| Check | Command | Requirement |
|---|---|---|
| Dart formatting | <code>dart format --output=none --set-exit-if-changed lib test integration_test</code> | Flutter/Dart |
| Flutter analysis | <code>flutter analyze</code> | Dependencies installed |
| Flutter tests | <code>flutter test</code> | Dependencies installed |
| Edge tests | <code>node --test supabase/functions/punch_receipt.test.ts</code> | Node.js 24+ |
| PostgreSQL tests (pgTAP) | <code>npx supabase test db</code> | Local Supabase and Docker |
| Migration replay and 030/031/032 → 033 upgrades | <code>bash scripts/verify_migrations_upgrade.sh</code> | Bash, Docker, local PostgreSQL container |

The migration script creates isolated temporary test databases and removes them afterward; it does not reset the working <code>postgres</code> database. CI uses <code>supabase_db_dawam_app</code> by default. Set <code>DAWAM_PG_CONTAINER</code> if your local database container has a different name.

Run the Edge Function handler tests with:

~~~bash
node --test supabase/functions/punch_receipt.test.ts
~~~

Run Flutter checks with:

~~~powershell
dart format --output=none --set-exit-if-changed lib test integration_test
flutter analyze
flutter test
~~~

GitHub Actions runs the Flutter, Node, and Supabase/pgTAP jobs for pull requests targeting <code>main</code> and pushes to <code>main</code>.

### 6. Debug and release builds

Build a local development APK after configuring <code>.env</code>:

~~~powershell
flutter build apk --debug --dart-define-from-file=.env
~~~

This is a local test build, not a published production package. CI's non-production build is not a public release either.

The Debug-signing fallback is intentionally disabled for Release. A Release build fails unless production signing details are supplied outside Git through <code>android/key.properties</code> (see <code>android/key.properties.example</code>) or these environment variables:

- <code>DAWAM_KEYSTORE_PATH</code>
- <code>DAWAM_KEYSTORE_PASSWORD</code>
- <code>DAWAM_KEY_ALIAS</code>
- <code>DAWAM_KEY_PASSWORD</code>

Never commit a keystore, passwords, or signing material. Build a signed release with:

~~~powershell
flutter build apk --release --dart-define-from-file="<path-to-external-client-config>"
~~~

The current <code>1.0.0+3</code> package is recorded as an unpublished private draft, not a public download.

## Tests and current status

The latest documented verification snapshot in the repository is dated 29 December 2026:

| Check | Latest recorded result |
|---|---|
| <code>dart format</code> | PASS · no diffs across 160 files |
| <code>flutter analyze</code> | PASS · <code>No issues found</code> |
| <code>flutter test</code> | PASS · <code>162/162</code> |
| Edge Function tests | PASS · <code>8/8</code> on 29 December 2026 |
| pgTAP | Last recorded success on 26 December 2026 · 28 files and 504/504 assertions; the 29 December rerun was blocked because Docker was unavailable |
| <code>verify_migrations_upgrade.sh</code> | Last recorded success on 26 December 2026 · 4 isolated databases; not rerun on 29 December because Docker was unavailable |
| Acceptance matrix | 30 PASS and 6 PARTIAL out of 36 cases |

The partial cases are not full passes. They include a live QR camera scan, sign-in with a second Google account, two-physical-device concurrency checks, and an independent GitHub review. See [Recorded Verification Results](docs/local/verification.md) and [TODO.md](TODO.md) before describing the release as publicly ready.

## Common troubleshooting

- **Docker or Supabase will not start:** make sure Docker is running and WSL integration is available when using WSL. Run <code>npx supabase status</code> after starting the stack.
- **The device cannot reach the local API:** check <code>adb devices</code>, then run <code>adb reverse tcp:54321 tcp:54321</code>. Confirm <code>SUPABASE_URL</code> matches the connection method.
- **Dart defines are not loaded:** ensure the file passed to <code>--dart-define-from-file</code> is either valid JSON or a <code>KEY=VALUE</code> environment file, and that it contains the required real local values. The checked-in <code>.env.example</code> is a template you can copy to <code>.env</code> after confirming no existing file would be overwritten, then replace its placeholders. Never put a <code>service_role</code> key or private server credential in client configuration.
- **Generated files are stale:** run <code>flutter gen-l10n</code>, then <code>dart run build_runner build --delete-conflicting-outputs</code>.
- **<code>backend_upgrade_required</code> appears when saving a branch:** confirm that the local Supabase environment has applied the required forward migrations, especially <code>031</code>, <code>032</code>, and <code>033</code>.
- **Release build reports <code>Dawam release signing is not configured</code>:** this is an intentional safety guard. Configure Release signing outside Git; do not use a Debug signing fallback.

## Documentation and contributions

| Area | References |
|---|---|
| Product | [SRS](docs/01-Product/SRS.md) · [Decisions](docs/01-Product/Decisions.md) · [Time Rules](docs/01-Product/Time-Rules.md) |
| Architecture and APIs | [System Architecture](docs/02-Architecture/System-Architecture.md) · [Folder Structure](docs/02-Architecture/Folder-Structure.md) · [API Contracts](docs/02-Architecture/Contracts.md) |
| Database and security | [Database Design](docs/03-Database/Database-Design.md) · [ERD](docs/03-Database/ERD.md) · [Access and RLS](docs/03-Database/Access.md) · [UML](docs/04-UML/UML.md) |
| Design and delivery | [Screen Map](docs/05-Design/Screen-Map.md) · [Aurora Glass](docs/05-Design/Aurora-Glass.md) · [Acceptance Matrix](docs/06-Delivery/Acceptance.md) · [Readiness](docs/06-Delivery/Readiness.md) · [Verification Results](docs/local/verification.md) · [Remaining Tasks](TODO.md) |
| Operations and privacy | [Local Supabase](docs/local/supabase.md) · [Local Google OAuth](docs/local/google-auth.md) · [Deployment and Rollback](docs/operations/deployment-and-rollback.md) · [Auth and SMTP](docs/operations/auth-smtp-google.md) · [Privacy and Support](docs/operations/privacy-and-support.md) |
| User guides | [Manager Guide](docs/guides/manager-guide-en.md) · [Employee Guide](docs/guides/employee-guide-en.md) |
| Website | [Public Website](https://dawam.minaromany.online/?lang=en) · [Privacy Policy](https://dawam.minaromany.online/privacy?lang=en) |

For contributions, create a dedicated branch for each change, update affected documentation and tests, and open a pull request to <code>main</code> for independent review. Do not rewrite published migrations or bypass CI. See the [Implementation Plan](docs/06-Delivery/Implementation-Plan.md) and [CI workflow](.github/workflows/ci.yml).

For technical support or privacy requests, contact <code>minaromanyofficial@gmail.com</code>.

---

<p align="center">
  <sub>Dawam · Attendance, check-out, and working time only · Android</sub>
</p>
