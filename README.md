# LoqClock

A native macOS menu bar utility for tracking work and overtime. LoqClock keeps your time records on your Mac, without accounts, cloud sync, telemetry or application-initiated network requests.

**Status:** personal beta. The source is available for evaluation; no signed/notarized public installer is provided. Make a backup before using it with your own time records. Storage failure handling and real-world import validation are still on the release checklist.

## Features

- Start, stop and resume work directly from the menu bar.
- Set your target hours and lunch break, with overrides for individual days.
- Review daily, weekly, monthly and total balances and estimated leave times.
- Browse and edit recorded days; export analytics reports.
- Import and export JSON or CSV explicitly. Local recovery snapshots protect against destructive edits.

Unrecorded dates count as zero work and zero expected time. The app does not infer a work schedule, holidays or vacation days.

## Requirements

- Apple Silicon Mac, macOS 14 or newer
- Xcode with a Swift toolchain compatible with the package manifest

## Development

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
swift build
swift test
```

The tests use in-memory state or temporary SQLite databases, not personal time records. See [architecture](ARCHITECTURE.md) for the application boundaries and [product specification](PRODUCT_SPEC.md) for calculation rules.

## Build a distributable app

```sh
./Packaging/build-app.sh
./Packaging/validate-release.sh
```

The app bundle and disk image are written to `Artifacts/`. Signing, notarization and release publishing are separate, explicit steps described in [RELEASE.md](RELEASE.md).

## Data and privacy

The application stores settings and work sessions in SQLite in the user's Application Support directory. Recovery snapshots are local; no automatic exports are written. Users choose the destination of every export. There is no in-app update check; new versions are installed manually.

The build process may fetch the pinned GRDB dependency. This is separate from the application, which has no online functionality.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) for development and privacy guidelines.

## License

LoqClock is licensed under [GPL-3.0-only](LICENSE). The [third-party notice](NOTICE) includes the MIT-licensed GRDB.swift dependency.
