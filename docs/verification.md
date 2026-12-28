# Release verification

## Automated checks

Run with the installed Xcode toolchain on an Apple Silicon Mac:

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
swift test
./Packaging/build-app.sh
./Packaging/validate-release.sh
```

As of 2026-12-25, the Swift Testing suite passes 67 tests across 8 suites. The suite covers calculation and validation rules, state transitions, import/export, recovery behavior and a real disposable SQLite database reopened during and after a tracking session. It also checks legacy online settings do not reappear, recovery restores the selected record, and retention is capped at five snapshots. No tests use personal data. The Apple Silicon release bundle and DMG also build and pass the layout, architecture and metadata validation script; this is not yet a signed/notarized or GUI-tested release.

## Remaining release checks

- Exercise the packaged app in light and dark appearance using a disposable database.
- Verify interruption, sleep, midnight, DST, clock changes and time-zone transitions.
- Verify storage errors are visible and do not silently replace records. Validate compatibility with existing database fixtures. The legacy `additionalBreaks` import field is not stored in `work_days` or counted by the current multi-session calculation; confirm the intended compatibility behavior before migration.
- Verify runtime network denial on an App Sandbox build without network entitlements. Plan existing database migration explicitly before changing the sandbox/container location.
- For public distribution, sign and notarize the final artifact and verify Gatekeeper on a clean system.

The application has no runtime network client; this is a source-level finding, not yet a sandbox enforcement test. No production installation or personal data migration has been performed.

### Isolated interactive review (2026-12-27)

`Packaging/build-review.sh` creates `Artifacts/LoqClock Test.app`, a debug-only
review bundle (`com.gepluse.loqclock.review`). Its working and recovery databases
are stored under `~/Coding/LoqClock-Test`, separate from the production application
support folder. Login-item registration is disabled in this runtime. Test only
synthetic entries; use the normal app's manual export only when deliberately
choosing a destination. The production bundle and its data are not replaced.

The 68-test suite passed on 27 December, including the review runtime's database
reopen and disabled login-item integration. The review bundle signature was
verified, the app was launched, and the isolated database was created with zero
work days/sessions. The user-facing manual UI review and production storage
failure handling remain open. The existing release DMG is not this review build.

The 27 December interactive review exposed that the planned break editor was
hidden on multi-session days. It is now available for each day, independently
from the default. Actual gaps remain excluded from net work; the projection for
an active multi-session day adds only the remaining planned break (if applicable
under the existing break threshold). Completed multi-session balances do not
change when the planned break is edited. Single-session assumed deductions
retain their existing behavior and are labeled as such. Regression tests cover
15/45/75-minute gaps against a 45-minute plan, a fulfilled target, and persistence
of the per-day override without changing defaults.

The latest isolated review build includes the menu bar and per-day break fixes. On 28 December 2026, all 71 Swift tests across 8 suites passed again using temporary and in-memory stores. The public source publication is not a production release; the remaining storage failure, import, and signing checks still apply.
