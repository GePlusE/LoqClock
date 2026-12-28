# Architecture

LoqClock is a single Swift Package executable target with native SwiftUI/AppKit UI and GRDB for SQLite persistence. The test target exercises domain behavior and storage through the same module.

| Directory | Responsibility |
| --- | --- |
| `App` | Application entry point, lifecycle and single-instance handling |
| `Models` | Codable domain values (`LocalDay`, `WorkDayEntry`, `WorkSession`, `AppSettings`, `AppState`) |
| `Logic` | Time calculation, validation, report generation and demo history |
| `Persistence` | Observable state transitions (`LoqClockStore`), SQLite adapter and recovery snapshots |
| `ImportExport` | JSON/CSV encoding, decoding and conflict handling |
| `Views` | SwiftUI menu bar and windows, including AppKit file dialogs |

Views read the store and call its actions. The store coordinates domain logic, the persistence adapter and explicit transfer operations. The calculation and validation logic does not need to access SQLite or the UI. The persistence adapter exposes `load` and `save` closures, allowing tests to use in-memory state; SQLite round-trip tests use a temporary directory.

## Storage compatibility

SQLite writes use a transaction. The database migration identifier is retained for compatibility with existing installs. `work_days`, `work_sessions` and `settings` are the core tables. Recovery snapshots are bounded and stored separately in `Recovery.sqlite`; legacy JSON recovery files remain readable. JSON/CSV transfers are user-initiated.

## Privacy boundary

The app has no service client, account, analytics telemetry or updater. Build-time dependency resolution and release publishing are outside the runtime boundary. Sandbox hardening and failure-mode tests are tracked in [verification](docs/verification.md).
