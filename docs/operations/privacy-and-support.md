# Dawam Privacy, Android Permissions & Support Policy

## 1. Android Permissions Audit (`com.dawam.dawam`)

| Permission | Justification | When Requested |
|---|---|---|
| `INTERNET` / `ACCESS_NETWORK_STATE` | Mandatory online attendance submission, server time, and manager operations | Install-time (normal) |
| `CAMERA` | Scanning a branch QR code when the branch session requires QR (`android:required="false"`) | Runtime, only when employee opens QR scan |
| `ACCESS_FINE_LOCATION` / `ACCESS_COARSE_LOCATION` | Foreground one-shot GPS reading during a punch when the branch session requires location (`android:required="false"`) | Runtime, only during a location-enabled punch attempt |
| `USE_BIOMETRIC` / `USE_FINGERPRINT` | Unlocking a background-locked manager session (`Q16`) | Runtime, on manager lock screen |

- **No background location permission** is declared or used.
- **No broad storage permission** is declared; CSV export and Excel/CSV import use the Android system Storage Access Framework picker (`ACTION_GET_CONTENT` / `ACTION_CREATE_DOCUMENT`).
- **Release manifest hardening**: `android:allowBackup="false"`, `android:usesCleartextTraffic="false"` (debug-only override in `src/debug/AndroidManifest.xml`), and only `MainActivity` is exported for launcher + `dawam://` deep links (`flutter_deeplinking_enabled="false"`).

## 2. Location & Personal Data Handling

- Employee GPS coordinates are captured **on demand** only when a branch policy requires location verification and are never displayed back in raw form to employees or exported in CSV reports.
- Raw `location_evidence` and `punch_attempts` rows are protected by RLS and are not exposed to `anon` or general queries; access is strictly restricted to authorized server-side verification and documented business governance.
- Employee PINs are hashed with salted password hashing (`pgcrypto`) inside `public.employee_secrets` (RLS enabled with zero direct client policies). Cleartext PINs are shown once on creation/reset and never stored or logged.
- External error logs and receipts exclude raw GPS coordinates, PINs, auth tokens, and service credentials.

## 3. Data Retention & Governance

- Attendance punches, manual correction revisions (`punch_revisions`), audit events (`audit_events`), and monthly branch closures (`closures`) are retained as permanent company business records.
- Raw `location_evidence` and rejected `punch_attempts` retention periods should be formally confirmed by the company owner before onboarding live employees.

## 4. Support & Incident Response

- **Employee support**: Employees facing unknown punch outcomes (`S04`/`S05`), forgotten PINs, or out-of-range rejections contact their company manager (who can verify records, issue manual corrections with reason, or reset PINs).
- **Manager support**: For account recovery, use the in-app password reset link (`dawam://auth/recovery`). For technical incidents or release regressions, report the app version (`1.0.0+1`), branch/company context (no PINs or tokens), and timestamp to the repository maintainer via the official Dawam support channel.
