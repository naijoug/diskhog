# DiskHog Project Structure

This navigation map was checked against the repository on September 20, 2026. Generated build products are omitted.

## Repository Tree

```text
diskhog/
├── AGENTS.md
├── CLAUDE.md -> AGENTS.md
├── README.md
├── .kiro/specs/diskhog/                 # Historical MVP requirements, design, and task records
├── designs/diskhog-redesign.design/     # Visual reference selected by the UI redesign plan
├── diskhog-redesign.design/             # Additional design export; not an app source directory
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
    │   ├── TESTING_GUIDE.md            # Scoped development checks and manual release validation
    │   ├── BUILD_README.md             # Build workflow details
    │   ├── BUILD_CONFIGURATION.md      # Release configuration notes
    │   ├── PERMISSION_DETECTION.md     # Full Disk Access detection notes
    │   ├── SANDBOX_AND_PERMISSIONS.md  # Distribution and permission model
    │   ├── ACCESSIBILITY.md            # Accessibility notes
    │   ├── DISTRIBUTION_CHECKLIST.md   # Release checklist
    │   ├── CHANGELOG.md                # Project changes
    │   ├── OPTIMIZATION_SUMMARY.md     # Optimization history
    │   ├── TASK_21_SUMMARY.md          # Historical task summary
    │   └── .project-setup.md           # Historical setup notes
    └── scripts/                        # Build and verification helpers
        ├── build-release.sh
        ├── build-and-package.sh
        ├── create-dmg.sh
        ├── notarize-and-staple.sh
        ├── smoke-launch.sh
        ├── verify-build-config.sh
        └── test-permission-detection.sh
```

## Source Code Layout

### `DiskHog/DiskHog`

- `DiskHogApp.swift`: exposes the UI via `MenuBarExtra` and owns `AppBootstrap` as a state object.
- The same file defines `AppBootstrap` (dependency creation, scheduler ownership, initialization failure state, and UI-test window setup), `AppDependencies` (shared services), and `StartupErrorView`.
- `Services/UpdateService.swift` and `Views/UpdateControls.swift`: app-lifetime Sparkle updater, manual checks, automatic-check preference and gentle version reminders.
- `scripts/release.sh`, `prepare-updates.sh`, `release-assets.py`, and `release-config.sh`: signed candidate and GitHub draft pipeline; see [Automatic Updates](./AUTO_UPDATES.md).
- `Models/`: `DiskItem`, `DiskSnapshot`, `ChartDataPoint`, `DiskHogError`, `UsageAnalysis`, and `SpaceAttribution`.
- `Services/`:
  - `PermissionManager`: Full Disk Access detection and first-launch tracking.
  - `DiskScanService`: recursive scan engine with hidden-file coverage, skipped-path reporting, deep hotspot materialization, and a short-lived in-memory cache.
  - `StorageService.swift`: defines `SnapshotStoring`, JSON-backed `StorageService`, and `InMemoryStorageService` for previews and injected dependencies.
  - `ChartDataService`: line and pie chart aggregation.
  - `SnapshotScheduler`: activity-driven daily recording, one task owner, manual capture and retention cleanup. `GrowthAlerts` evaluates saved automatic records and feeds `GrowthAlertViews`.
  - `UsageAnalysisService`: complete captures and application attribution; `SpaceAttributionRules` and `SpaceAttributionEngine`: 4-category disjoint attribution, hotspot collapsing, multi-day windows, and hierarchical delta tree; `VolumeCapacity`: live volume capacity monitor; `RecordingSettings`: login-item integration.
  - `Logger`: console output through `print`; it does not write or rotate log files.
- `ViewModels/`:
  - `ContentViewModel`: permission gate and legacy tab selection.
  - `DiskUsageViewModel`: scan lifecycle, navigation, refresh, partial-scan warnings, and complete-scan snapshot creation.
  - `StatisticsViewModel`: snapshot loading and chart state.
- `Views/`:
  - `ContentView`: top-level shell.
  - `WelcomeView`: Full Disk Access onboarding.
  - `DiskUsageListView` and `DiskItemRow`: drill-down browser.
  - `StatisticsView`: legacy trend/category charts.
  - `GrowthDashboardView`: production `GrowthWorkspace` shell, `MenuRecordingSummary`, and `GrowthSampleData`.
  - `GrowthOverviewView`, `GrowthCulpritViews`, `GrowthDirectoryBrowserView`, `RecordingSettingsView`, and `GrowthComponents`: modular production screens (overview, culprit list/detail, directory delta tree, settings, and shared UI controls).
- `Models/CapacityForecast.swift` evaluates recent raw free space for `Views/CapacityForecastView.swift`. `Models/GrowthCSV.swift` encodes all matching overview rows.
- `Models/UsageAnalysis.swift` and `Models/SpaceAttribution.swift`: stable aggregates, comparable daily differences, and attribution report models. See [Daily Recording](DAILY_RECORDING.md).

## Test Layout

- `DiskHogTests` covers service and view-model behavior.
- `DiskHogUITests` focuses on launch and navigation smoke tests using deterministic launch flags such as `--ui-testing`.
- `DiskHog/scripts/smoke-launch.sh` provides a non-XCTest app launch smoke test for built products.
- UI/sample-data flags and the XCTest host select in-memory bootstrap storage and disable the scheduler; see [Test Isolation](./TESTING_GUIDE.md#test-isolation).
- Scan tests cover hidden-file inclusion and partial-scan snapshot suppression.

## Documentation Map

- Start with [Quick Reference](./QUICK_REFERENCE.md) for commands.
- Read [Guides Index](./guides/README.md) for architecture and onboarding docs.
- Use [Testing Guide](./TESTING_GUIDE.md) and [Build README](./BUILD_README.md) for validation and packaging work.
