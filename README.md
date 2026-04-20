# DiskHog

DiskHog is a native macOS menu bar app built with SwiftUI for answering two questions quickly:

- What is taking up space in my home directory right now?
- How has disk usage changed over time?

The documentation in this repository was reviewed against the current codebase on April 20, 2026.

## Current Architecture

DiskHog is organized as a small SwiftUI MVVM application with explicit service boundaries:

- `DiskHog/DiskHogApp.swift` bootstraps the app, builds `StorageService`, `DiskScanService`, and `SnapshotScheduler`, and exposes the app through `MenuBarExtra`.
- `ContentViewModel` owns top-level app state such as permission gating and tab selection.
- `DiskUsageViewModel` drives scanning, navigation, refresh, and snapshot creation for the disk usage screen.
- `StatisticsViewModel` loads persisted snapshots and transforms them into chart-ready data through `ChartDataService`.
- `PermissionManager`, `DiskScanService`, `StorageService`, `ChartDataService`, and `SnapshotScheduler` form the service layer.
- `DiskHogTests` covers the service and view-model layers; `DiskHogUITests` keeps a small smoke-test layer around launch and navigation.

One important implementation detail: the app-level scheduler and the tab-level views each construct their own service instances. That keeps responsibilities separated, but cache state is local to each instance rather than globally shared.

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

### Run tests

```bash
xcodebuild test \
  -project DiskHog/DiskHog.xcodeproj \
  -scheme DiskHog \
  -destination 'platform=macOS'
```

### Release and packaging helpers

```bash
./DiskHog/scripts/verify-build-config.sh
./DiskHog/scripts/build-release.sh
./DiskHog/scripts/create-dmg.sh
./DiskHog/scripts/test-permission-detection.sh
```

## Runtime Notes

- Real disk scans target the current user's home directory and rely on Full Disk Access for the best results.
- UI tests avoid live permission prompts with `--ui-testing` and can start directly in the statistics tab with `--ui-testing-statistics`.
- Snapshots are persisted as JSON files in `~/Library/Application Support/DiskHog/`.
- The menu bar app creates a daily snapshot through `SnapshotScheduler` and trims history older than 90 days.

## Documentation Map

- [Architecture Guide](DiskHog/docs/guides/architecture.md)
- [Onboarding Guide](DiskHog/docs/guides/onboarding.md)
- [Guides Index](DiskHog/docs/guides/README.md)
- [Project Structure](DiskHog/docs/PROJECT_STRUCTURE.md)
- [Quick Reference](DiskHog/docs/QUICK_REFERENCE.md)
- [Testing Guide](DiskHog/docs/TESTING_GUIDE.md)
- [Permission Detection](DiskHog/docs/PERMISSION_DETECTION.md)
- [Sandbox and Permissions](DiskHog/docs/SANDBOX_AND_PERMISSIONS.md)

## License

Copyright © 2026.
