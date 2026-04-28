# DiskHog Project Structure

This document reflects the repository layout reviewed on April 20, 2026.

## Repository Tree

```text
diskhog/
├── AGENTS.md
├── CLAUDE.md -> AGENTS.md
├── README.md
└── DiskHog/
    ├── DiskHog.xcodeproj/              # Xcode project and shared scheme
    ├── DiskHog/                        # Application source
    │   ├── Models/                     # Codable domain models and error types
    │   ├── Services/                   # Permission, scanning, storage, charts, logging, scheduling
    │   ├── ViewModels/                 # App and screen state
    │   ├── Views/                      # SwiftUI presentation
    │   ├── Assets.xcassets/            # App icons and menu bar assets
    │   ├── DiskHog.entitlements        # App entitlements
    │   ├── DiskHogApp.swift            # Menu bar app entry point
    │   └── Info.plist                  # App metadata
    ├── DiskHogTests/                   # Unit tests
    ├── DiskHogUITests/                 # UI smoke tests
    ├── docs/                           # Project documentation
    │   ├── guides/                     # Architecture and onboarding guides
    │   ├── plans/                      # Time-stamped remediation or planning notes
    │   ├── QUICK_REFERENCE.md          # Short command and doc index
    │   ├── PROJECT_STRUCTURE.md        # This file
    │   ├── TESTING_GUIDE.md            # Manual and release validation
    │   ├── BUILD_README.md             # Build workflow details
    │   ├── BUILD_CONFIGURATION.md      # Release configuration notes
    │   ├── PERMISSION_DETECTION.md     # Full Disk Access detection notes
    │   ├── SANDBOX_AND_PERMISSIONS.md  # Distribution and permission model
    │   ├── ACCESSIBILITY.md            # Accessibility notes
    │   ├── DISTRIBUTION_CHECKLIST.md   # Release checklist
    │   ├── CHANGELOG.md                # Project changes
    │   ├── OPTIMIZATION_SUMMARY.md     # Optimization history
    │   ├── TASK_21_SUMMARY.md          # Historical task summary
    │   └── .project-setup.md           # Local setup notes
    └── scripts/                        # Build and verification helpers
        ├── build-release.sh
        ├── build-and-package.sh
        ├── create-dmg.sh
        ├── verify-build-config.sh
        └── test-permission-detection.sh
```

## Source Code Layout

### `DiskHog/DiskHog`

- `DiskHogApp.swift`: bootstraps storage, scanning, and the background snapshot scheduler; exposes the UI via `MenuBarExtra`.
- `DiskHogApp.swift` also defines the lightweight `AppDependencies` bundle used to share services across the app shell and top-level screens.
- `Models/`: `DiskItem`, `DiskSnapshot`, `ChartDataPoint`, and `DiskHogError`.
- `Services/`:
  - `PermissionManager`: Full Disk Access detection and first-launch tracking.
  - `DiskScanService`: recursive scan engine with a short-lived in-memory cache.
  - `StorageService`: JSON snapshot persistence under Application Support.
  - `ChartDataService`: line and pie chart aggregation.
  - `SnapshotScheduler`: hourly check for daily snapshot creation and retention cleanup.
  - `Logger`: local file and console logging.
- `ViewModels/`:
  - `ContentViewModel`: permission gate and tab selection.
  - `DiskUsageViewModel`: scan lifecycle, navigation, refresh, and snapshot creation.
  - `StatisticsViewModel`: snapshot loading and chart state.
- `Views/`:
  - `ContentView`: top-level shell.
  - `WelcomeView`: Full Disk Access onboarding.
  - `DiskUsageListView` and `DiskItemRow`: drill-down browser.
  - `StatisticsView`: trend and category charts.

## Test Layout

- `DiskHogTests` covers service and view-model behavior.
- `DiskHogUITests` focuses on launch and navigation smoke tests using deterministic launch flags such as `--ui-testing`.

## Documentation Map

- Start with [Quick Reference](./QUICK_REFERENCE.md) for commands.
- Read [Guides Index](./guides/README.md) for architecture and onboarding docs.
- Use [Testing Guide](./TESTING_GUIDE.md) and [Build README](./BUILD_README.md) for validation and packaging work.
