# DiskHog

DiskHog is a native macOS menu bar app built with SwiftUI for answering two questions quickly:

- What is taking up space in my home directory right now?
- How has disk usage changed over time?

The architecture and development instructions below were checked against the code on September 20, 2026. Documentation review does not certify a release build.

## Current Architecture

DiskHog is organized as a small SwiftUI MVVM application with explicit service boundaries:

- `DiskHog/DiskHog/DiskHogApp.swift` exposes the app through `MenuBarExtra` and owns `AppBootstrap`, which creates shared dependencies and the snapshot scheduler, or presents an initialization error.
- `ContentViewModel` owns top-level app state such as permission gating and tab selection.
- `DiskUsageViewModel` drives scanning, navigation, refresh, and snapshot creation for the disk usage screen.
- `StatisticsViewModel` loads persisted snapshots and transforms them into chart-ready data through `ChartDataService`.
- `PermissionManager`, `DiskScanService`, `StorageService`, `ChartDataService`, and `SnapshotScheduler` form the service layer.
- `AppDependencies` keeps the scheduler, disk-usage screen, and statistics screen on the same storage, scan, and chart service instances. Storage is accessed through `SnapshotStoring`; previews and test startup use its in-memory implementation, and test startup disables the scheduler.
- `DiskHogTests` covers the service and view-model layers; `DiskHogUITests` keeps a small smoke-test layer around launch and navigation.

## Repository Layout

```text
.
├── AGENTS.md
├── CLAUDE.md -> AGENTS.md
├── README.md
└── DiskHog
    ├── DiskHog.xcodeproj
    ├── DiskHog
    │   ├── Models
    │   ├── Services
    │   ├── ViewModels
    │   ├── Views
    │   ├── Assets.xcassets
    │   ├── DiskHog.entitlements
    │   ├── DiskHogApp.swift
    │   └── Info.plist
    ├── DiskHogTests
    ├── DiskHogUITests
    ├── docs
    │   ├── PROJECT_STRUCTURE.md
    │   ├── QUICK_REFERENCE.md
    │   ├── TESTING_GUIDE.md
    │   └── guides
    └── scripts
```

## Development

### Open the project

```bash
open DiskHog/DiskHog.xcodeproj
```

### Build from the command line

```bash
xcodebuild \
  -project DiskHog/DiskHog.xcodeproj \
  -scheme DiskHog \
  -configuration Debug \
  -destination 'platform=macOS'
```

### Run unit tests

```bash
xcodebuild test \
  -project DiskHog/DiskHog.xcodeproj \
  -scheme DiskHog \
  -destination 'platform=macOS' \
  -only-testing:DiskHogTests
```

For a focused change, select its test class. See the [Testing Guide](DiskHog/docs/TESTING_GUIDE.md#development-verification) for affected-test, UI-test, and full-suite commands, plus current test isolation limits.

### Release and packaging

```bash
./DiskHog/scripts/build-and-package.sh --yes
```

This creates a local Release DMG and includes configuration verification and a startup smoke test. Use [Build and Packaging](DiskHog/docs/BUILD_README.md) for individual helpers and the [Release Process](DiskHog/docs/BUILD_CONFIGURATION.md#release-process) for Developer ID signing and notarization.

## Runtime Notes

- Real disk scans target top-level files and directories in the current user's home directory and rely on Full Disk Access for the best results.
- Real scans include hidden files and directories so common disk consumers such as dot-directories and Trash data are counted.
- Initial scans, refresh, and directory drill-down can be canceled from the loading state without persisting a partial snapshot.
- Partial scans surface a warning and do not write historical snapshots; charts are based on complete scan snapshots only.
- UI tests avoid live permission prompts with `--ui-testing` and can start directly in the statistics tab with `--ui-testing-statistics`.
- `smoke-launch.sh` runs a built app outside XCTest and catches startup crashes without relying on macOS UI automation.
- Snapshots are persisted as compact top-level summaries in JSON under `~/Library/Application Support/DiskHog/`. Existing snapshots remain readable, and save failures are shown in the disk-usage screen.
- The menu bar app schedules an hourly daily-snapshot check, cancels background work when the scheduler stops, avoids overlapping checks, and trims history older than 90 days.

## Documentation Map

- [Architecture Guide](DiskHog/docs/guides/architecture.md)
- [Onboarding Guide](DiskHog/docs/guides/onboarding.md)
- [Guides Index](DiskHog/docs/guides/README.md)
- [Project Structure](DiskHog/docs/PROJECT_STRUCTURE.md)
- [Quick Reference](DiskHog/docs/QUICK_REFERENCE.md)
- [Testing Guide](DiskHog/docs/TESTING_GUIDE.md)
- [Build and Packaging](DiskHog/docs/BUILD_README.md)
- [Permission Detection](DiskHog/docs/PERMISSION_DETECTION.md)
- [Sandbox and Permissions](DiskHog/docs/SANDBOX_AND_PERMISSIONS.md)

## License

Copyright © 2026.
