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
- Inspect the validation preview before confirming; imports commit atomically (all rows succeed or none are saved). Every row must resolve to a valid branch in the active company; choose a default branch for rows that omit one.
- An employee's **PIN** is shown only once on creation or reset and cannot be retrieved afterward. After import, use the per-employee setup action to hand over the PIN once.
- Use dated assignment changes for branch transfers, end of service, and rehire so historical records remain accurate.

## 4. Schedules, Shifts & Exceptions
- Define weekly schedules, including overnight shifts (attributed to the shift start workday in Cairo time). Save company, branch, or employee scopes, rest days, and per-day hours, and show the inherited source.
- Record leave, holidays, exemptions, and missions for one or more employees after confirming the summary; overlapping conflicts and edits to closed months are blocked automatically. Mission conflict consent is cleared if the employee, type, or dates change.

## 5. Branch Sessions, QR & Branch Links
- Start a branch session and choose whether **QR** and/or **GPS** verification is required. For a timed session, pick a future Cairo date and time, then confirm the displayed end. Indefinite sessions remain available.
- Display or share the branch QR code or deep link (`dawam://branch?token=...`). Rotate QR at any time to invalidate older tokens immediately.
- Manual session stop is clearly distinguished from automatic session expiry.

## 6. Alerts, Reviews & Manual Corrections
- The Dashboard and Alerts Center track missing check-ins/check-outs and pending lateness decisions automatically.
- Open a completed movement from the employee profile or an alert, then add, correct, void, or reclassify it with a reason. Corrections keep the original record and Cairo time, and reject stale concurrent edits.

## 7. Reports, CSV Export & Monthly Closure
- Reports (**Daily**, **Movements**, **Summary**) refresh only when you tap **Refresh**. Choose branch, department, and employee by name, then refresh. If a refresh fails, the last successful result and timestamp stay visible.
- **Export CSV** saves a UTF-8 file matching the displayed report run and active filters, with durations as `HH:MM`.
- Close months per branch once shifts have ended and all blockers are cleared. To adjust a closed month later, reopen the displayed closure revision with a documented reason.

## 8. Troubleshooting
- **Month cannot be closed**: Check the localized blocker checklist on Review Closure (unfinished shifts, pending reviews, missing check-in/out, missing schedules).
- **Closure updated in another session**: Reload the latest closure revision before confirming reopen.
- **Forgot password**: Request a recovery email from the sign-in screen to reset your password via `dawam://auth/recovery`.
- **Scope & privacy**: Dawam tracks attendance and working time only (no payroll or salary calculations). Review the public privacy policy at [https://dawam.minaromany.online/privacy?lang=en](https://dawam.minaromany.online/privacy?lang=en) or contact manager support at `minaromanyofficial@gmail.com`.
