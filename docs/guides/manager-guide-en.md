# Manager Guide · Dawam App

Welcome to **Dawam** for Android attendance and check-out management.

## 1. First Setup & Sign-In
- Open Dawam and choose **Manager sign-in**.
- Register with your email and confirm via the verification link, or sign in with Google when enabled in your build.
- Leaving the app to the background — including opening the Android file picker for import or CSV export — **immediately locks** the manager session (`Q16`). Unlock with device credentials or sign in again to continue.

## 2. Companies, Branches & Departments
- One manager account can own multiple companies; switching companies strictly isolates dashboards, employees, alerts, reports, and closures.
- Configure each branch's name, GPS coordinates, and allowed verification radius in whole meters (defaults to **50 m**, accepts any positive whole number with a quick reset to 50 m; edits take effect immediately on active and stopped sessions without altering past attendance records or reports).

## 3. Employees, PINs & Bulk Import
- Add employees individually (up to 100 active employees per company) or import a batch from **CSV** or **Excel**.
- Inspect the validation preview before confirming; imports commit atomically (all rows succeed or none are saved).
- An employee's **PIN** is shown only once on creation or reset and cannot be retrieved afterward.
- Use dated assignment changes for branch transfers, end of service, and rehire so historical records remain accurate.

## 4. Schedules, Shifts & Exceptions
- Define weekly schedules, including overnight shifts (attributed to the shift start workday in Cairo time).
- Record leave, holidays, exemptions, and missions; overlapping conflicts and edits to closed months are blocked automatically.

## 5. Branch Sessions, QR & Branch Links
- Start a branch session specifying expiry time and whether **QR** and/or **GPS** verification is required.
- Display or share the branch QR code or deep link (`dawam://branch?token=...`). Rotate QR at any time to invalidate older tokens immediately.
- Manual session stop is clearly distinguished from automatic session expiry.

## 6. Alerts, Reviews & Manual Corrections
- The Dashboard and Alerts Center track missing check-ins/check-outs and pending lateness decisions automatically.
- Every manual correction preserves the original record, Cairo timestamp, and mandatory reason in the audit trail, rejecting stale concurrent edits.

## 7. Reports, CSV Export & Monthly Closure
- Reports (**Daily**, **Movements**, **Summary**) refresh only when you tap **Refresh**. If a refresh fails, the last successful result and timestamp stay visible.
- **Export CSV** saves a UTF-8 file matching the displayed report run and active filters.
- Close months per branch once shifts have ended and all blockers are cleared. To adjust a closed month later, reopen the displayed closure revision with a documented reason.

## 8. Troubleshooting
- **Month cannot be closed**: Check the localized blocker checklist on Review Closure (unfinished shifts, pending reviews, missing check-in/out, missing schedules).
- **Closure updated in another session**: Reload the latest closure revision before confirming reopen.
- **Forgot password**: Request a recovery email from the sign-in screen to reset your password via `dawam://auth/recovery`.
- **Scope & privacy**: Dawam tracks attendance and working time only (no payroll or salary calculations). Review the public privacy policy at [https://dawam.minaromany.online/privacy?lang=en](https://dawam.minaromany.online/privacy?lang=en) or contact manager support at `minaromanyofficial@gmail.com`.
