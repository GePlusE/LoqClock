# Development guide

Read [PRODUCT_SPEC.md](PRODUCT_SPEC.md) for product rules and [ARCHITECTURE.md](ARCHITECTURE.md) for code boundaries.

- Preserve the local-only design: no accounts, sync, telemetry, runtime network activity or automatic exports. Keep recovery data local and retain import compatibility.
- Keep the menu bar icon-only. Unrecorded dates contribute zero worked, expected and balance minutes.
- Defaults are 480 work minutes and 60 lunch minutes; both can be overridden per day.
- Prefer native macOS UI, explicit state transitions and small, focused changes. Don't add features outside the agreed scope.
- Run `swift test` with Xcode before committing. Tests must use temporary or in-memory stores; never use an existing user's database. For UI changes, verify light and dark appearance using test data.
- Migrations must preserve existing records; don't rename applied migration identifiers.
- Validate new release artifacts locally. Publishing, installing over an existing app and migrating personal data are separate decisions.
