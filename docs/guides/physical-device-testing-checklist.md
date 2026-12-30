# Android Physical Device Testing Checklist

Use this checklist for manual acceptance testing on authorized Android test devices. Record actual observations; do not infer a pass from code review or automated test results.

## 1. Test Environment

| Field | Value |
|---|---|
| Tester name | |
| Test date | |
| Application version | |
| Build number | |
| Android version | |
| Device model | |
| Backend environment | |
| Network connection | |

## 2. Installation and Startup

- [ ] Install the application cleanly on the test device.
- [ ] Update an existing installation and verify that permitted application data is retained.
- [ ] Cold-start the application successfully.
- [ ] Verify operation with no development computer connected.
- [ ] Test using Wi-Fi.
- [ ] Test using mobile data.

## 3. Authentication

- [ ] Sign in with an authorized email and password.
- [ ] Complete email verification.
- [ ] Complete password recovery.
- [ ] Sign in using Google Sign-In.
- [ ] Sign in using a second authorized Google account.
- [ ] Put the application in the background and verify that the manager interface locks.
- [ ] Sign out and verify the resulting session state.

## 4. QR Code Verification

- [ ] Scan a valid branch QR code using the physical device camera.
- [ ] Open a valid branch deep link.
- [ ] Renew a branch session without rotating its QR code; verify that the existing QR remains valid.
- [ ] Rotate the branch QR code.
- [ ] Verify that the previous QR code is rejected after rotation.
- [ ] Verify that a QR code for another branch is rejected.
- [ ] Verify that opening a QR/deep link does not submit attendance automatically.

## 5. GPS Verification

- [ ] Verify that the location-permission explanation is shown when required.
- [ ] Grant location permission and verify the location flow.
- [ ] Deny location permission and verify the safe, expected response.
- [ ] Record attendance from inside the branch's configured verification radius.
- [ ] Verify rejection from outside the configured verification radius.
- [ ] Test branches configured with different verification radii.
- [ ] Test weak-accuracy and outdated location readings.
- [ ] Disable GPS verification and verify that no location reading is requested for the attendance attempt.

## 6. Attendance Recording

- [ ] Record a successful check-in.
- [ ] Record a successful check-out for an eligible open attendance period.
- [ ] Verify the five-minute duplicate/opposite-action prevention rule.
- [ ] Test repeated and opposite attendance actions, including a repeated request with the same attempt identity.
- [ ] Interrupt the network during an attendance submission and verify the displayed state.
- [ ] Recover an unknown submission outcome and verify that the same attempt is recovered without creating a duplicate movement.
- [ ] On a shared device, verify that employee attempt fields and transient employee/QR data are cleared after the attempt is resolved or abandoned as specified.

## 7. Two-Device Testing

- [ ] Submit attendance concurrently from two independent devices for the same employee/attempt scenario.
- [ ] Verify that concurrent submissions cannot create duplicate database records.
- [ ] Attempt concurrent corrections of the same attendance record from two devices.
- [ ] Verify that an outdated correction is rejected.
- [ ] Verify that the device receiving a version conflict can refresh and display the current record.

## 8. Arabic and English Interface

- [ ] Verify Arabic layout and right-to-left (RTL) direction.
- [ ] Verify English layout and left-to-right (LTR) direction.
- [ ] Switch languages and verify that the visible interface updates.
- [ ] Restart the application and verify that the saved language preference is retained.
- [ ] Check light and dark appearance where supported by the application.
- [ ] Check layouts on small screens.
- [ ] Increase system text scaling and check for clipped or inaccessible content.
- [ ] Open the keyboard on relevant forms and verify that fields and actions remain visible and usable.

## 9. Test Results

Record one row per executed test. Leave actual results blank until the test is performed.

| Test ID | Test description | Expected result | Actual result | Status | Notes |
|---|---|---|---|---|---|
| T01 | QR scan and branch deep link | Opens the employee flow without submitting attendance | | NOT RUN | |
| T03 | Authentication and manager lock | Authorized authentication works; manager interface locks on backgrounding | | NOT RUN | |
| T05 | PIN reset during an active attempt | New PIN is handled securely; previous proof is invalidated | | NOT RUN | |
| T06 | Employee import | Invalid/duplicate rows are reported; no partial import occurs | | NOT RUN | |
| T07 | Employee branch transfer | Transfer rules are enforced and historical movements retain their branch | | NOT RUN | |
| T09 | QR session renewal and rotation | QR remains valid across renewal and old QR is rejected after rotation | | NOT RUN | |
| T12 | Attendance timing and concurrency | Five-minute rule is enforced and duplicate movements are prevented | | NOT RUN | |
| T13 | GPS radius and reading quality | Configured per-branch radius and location freshness/accuracy rules are enforced | | NOT RUN | |
| T14 | GPS rejection and disabled verification | Correct rejection evidence is retained without exposing branch coordinates | | NOT RUN | |
| T15 | Unknown attendance outcome | Same attempt is recovered without duplicate attendance | | NOT RUN | |
| T16 | Company data isolation | Unauthorized company data access is denied | | NOT RUN | |
| T17 | Schedule inheritance | Effective schedule follows exception, employee, branch, then company priority | | NOT RUN | |
| T25 | Mission and exemption handling | Mission/exemption behavior follows the documented time rules | | NOT RUN | |
| T26 | Concurrent attendance correction | One current-version correction succeeds; stale changes are rejected | | NOT RUN | |
| T28 | Report freshness | Last successful report remains visible and is marked stale when applicable | | NOT RUN | |
| T30 | Closed-month protection | Closed data is protected until an authorized, reasoned reopening | | NOT RUN | |
| T32 | CSV export | Export matches selected report filters and displayed data | | NOT RUN | |
| T33 | Localization and accessibility | Language, direction, scaling, and screen layout remain usable | | NOT RUN | |
| T35 | Privacy of diagnostic evidence | Evidence contains no personal data, credentials, PINs, QR tokens, or GPS coordinates | | NOT RUN | |

Supported statuses: **PASS**, **FAIL**, **BLOCKED**, **NOT RUN**.

## 10. Privacy and Safety

- [ ] Use authorized test data only.
- [ ] Avoid exposing personal employee information in notes or evidence.
- [ ] Never publish PINs or authentication credentials.
- [ ] Never include exact GPS coordinates in public evidence.
- [ ] Avoid uploading live QR codes.
- [ ] Remove sensitive information from screenshots before sharing them.

Record deviations and blockers without including secrets or personal data. Refer to the repository's SRS and acceptance matrix for the authoritative requirement wording and expected behavior.
