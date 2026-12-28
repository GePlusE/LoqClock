# Architecture review — 2026-12-25

## State coordination and database adapter [Strong]

`LoqClockStore.swift` combined observable state, SQLite schema and queries, domain values and demo generation (687 lines). Those responsibilities change for different reasons. The existing closure-based storage interface already provides a useful seam, so splitting the implementation requires no new abstraction and does not change call sites or schema. Extracted `LoqClockPersistence`, `AppState` and `DemoHistory` into their respective directories. Full suite passed before and after the extraction.

## Menu bar view [Worth exploring]

The overview is sizeable and contains file-dialog coordination, summary rendering and controls. Removed unused computed properties and renamed the remaining summary-row view to describe its purpose. A larger view split can wait until visual and interaction tests are available.

## Storage failure behavior [Strong]

The live adapter originally falls back to in-memory state after initialization errors, and the store assumes saves succeed. This is a risk for a time-tracking application. Address separately with explicit failure behavior and fault-injection tests; do not combine persistence behavior changes with structural refactoring.

## Not recommended

- Splitting the small app into multiple Swift packages or introducing service protocols solely for appearance.
- Renaming applied database migrations or changing persisted data for cosmetic consistency.
- Rewriting commit history. The tests and maintainable changes are the evidence of quality.
