## 1. Summary

<!-- Explain what changed, why the change was necessary, and what problem it solves. -->
[Describe the change, its reason, and the problem it addresses.]

## 2. Related Issues and Requirements

- **Related GitHub issue:** [#issue-number or N/A]
- **SRS requirement:** [Reference, e.g. R01, or N/A]
- **Acceptance test ID:** [Reference, e.g. T03, or N/A]

## 3. Type of Change

Select all that apply.

- [ ] Bug fix
- [ ] New feature
- [ ] Documentation
- [ ] UI or UX improvement
- [ ] Refactoring
- [ ] Performance improvement
- [ ] Database migration
- [ ] Test improvement
- [ ] CI or workflow improvement
- [ ] Other

## 4. Affected Areas

Select all that apply.

- [ ] Authentication
- [ ] Company and branch management
- [ ] Employee management
- [ ] Attendance recording
- [ ] QR and GPS verification
- [ ] Schedules and leave
- [ ] Reports and exports
- [ ] Dashboard and notifications
- [ ] Database
- [ ] Edge Functions
- [ ] Localization
- [ ] Documentation
- [ ] Other

## 5. Changes Made

<!-- Summarize the main implementation changes. -->
- [Change 1]
- [Change 2]
- [Change 3]

## 6. Testing

Use **PASS**, **FAIL**, **NOT RUN**, or **NOT APPLICABLE** for each result. Add useful details in Notes. For documentation-only changes, application and backend tests that do not apply may be marked **NOT APPLICABLE**. Do not report a check as PASS unless it was run and passed.

| Verification | Result | Notes |
|---|---|---|
| Flutter formatting | | |
| Flutter analyze | | |
| Flutter tests | | |
| Android integration tests | | |
| Edge Function tests | | |
| Database tests | | |
| Migration verification | | |
| GitHub Actions | | |
| Manual testing | | |

## 7. Screenshots or Evidence

<!-- Optional: add before/after screenshots or sanitized test evidence when relevant. -->
Add relevant screenshots or sanitized evidence here, if available. Screenshots are optional when the change does not affect the user interface.

## 8. Database and Compatibility

<!-- Complete what applies. Documentation-only changes may mark this section N/A. -->
- **New migration required:** [Yes / No / N/A]
- **Backend deployment required:** [Yes / No / N/A]
- **Existing application versions remain compatible:** [Yes / No / N/A; explain if needed]
- **Rollback or recovery instructions needed:** [Yes / No / N/A; add instructions or a reference if needed]

## 9. Privacy and Configuration Checklist

Confirm each item before submitting.

- [ ] No credentials or private configuration were committed.
- [ ] No employee PINs were exposed.
- [ ] No personal employee information was included.
- [ ] No live QR codes or exact GPS coordinates were published.
- [ ] Existing company data isolation was preserved, where applicable.

## 10. Contributor Checklist

Confirm each item before submitting.

- [ ] I reviewed my own changes.
- [ ] I verified the intended scope.
- [ ] I added or updated relevant tests, where applicable.
- [ ] I updated affected documentation.
- [ ] I checked Arabic and English support, where applicable.
- [ ] I checked relevant error and loading states.
- [ ] I reported known limitations honestly.
- [ ] This pull request is ready for independent review.

## 11. Additional Notes

<!-- Optional: include known limitations, remaining work, deployment considerations, or points needing reviewer attention. -->
[Add any additional notes, or write N/A.]
