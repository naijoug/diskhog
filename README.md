# DiskHog

DiskHog is a native macOS menu bar app built with SwiftUI that shows current disk capacity when you open the menu or analysis window. Its daily records answer two questions:

- Which applications and directories are taking up space?
- Which ones have grown since the previous recorded day?

Daily recording and growth analysis were added on October 26, 2026. See [Daily Recording](DiskHog/docs/DAILY_RECORDING.md) for exact scan scope, measurement, and limitations. Documentation review does not certify a release build.

## Current Architecture

DiskHog is organized as a small SwiftUI MVVM application with explicit service boundaries:

- `DiskHog/DiskHog/DiskHogApp.swift` exposes the app through `MenuBarExtra` and owns `AppBootstrap`, which creates shared dependencies and the snapshot scheduler, or presents an initialization error.
- `ContentViewModel` handles permission gating and legacy tab selection. `GrowthWorkspace` owns the production tabs.
- `DiskUsageViewModel` drives scanning, navigation, refresh, and snapshot creation for the disk usage screen.
- `GrowthWorkspace` presents the production overview, application details, directory analysis and settings. `UsageAnalysisService` captures aggregates. `SpaceInsightsCoordinator` loads the selected snapshots and asks `SpaceAttributionEngine` to compute the growth report. The earlier statistics/list screens remain available for previews and tests.
- `PermissionManager`, `DiskScanService`, `StorageService`, `ChartDataService`, and `SnapshotScheduler` form the service layer.
- `AppDependencies` shares one recorder across the menu bar and resizable analysis window. Storage is accessed through `SnapshotStoring`; previews and test startup use in-memory storage and disable background recording.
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

To build a signed, notarized candidate with automatic update support using your external Apple signing configuration and local Keychain credentials:

```bash
./DiskHog/scripts/release.sh
# Optionally upload the verified candidate to a GitHub draft:
./DiskHog/scripts/release.sh --draft
```

See [Automatic Updates and Signed Releases](DiskHog/docs/AUTO_UPDATES.md) for versioning, key storage, release assets, and upgrade acceptance. Version 1.0 requires one manual installation to gain update support.

## Runtime Notes

- The menu bar opens a resizable **空间变化** window with daily trends, growth rankings by bytes or percentage, daily change per entry, and expandable details for failed scans.
- Use the lightning bolt in **空间排行** to find recent spikes, including items that have since stopped growing. Open a row to see its recent pattern and the dates of its largest increase. [How growth patterns work](DiskHog/docs/DAILY_RECORDING.md#recent-growth-patterns)
- Use the bell to watch an application or directory between automatic records. The overview can export all matching rows to CSV and estimate when free space will reach a selected threshold. Xcode details group DerivedData by project, and directory rows show each child's share of its parent.
- Enable **登录时启动** in Settings for unattended recording after login. The running menu bar app checks at launch, wake/session activity, and date changes; closing the analysis window leaves recording active, while quitting stops it.
- A complete automatic scan establishes one baseline per local day. Manual scans update a separate latest record. Cancellation, lost permission or incomplete scans do not create history.
- Default scan roots are the home directory including hidden items and `/Applications`; Settings can also include system `/Library` and the current user’s Darwin cache and temporary directories. This does not cover all users, protected system data or external disks. New records use file allocated space to handle sparse virtual disks; legacy logical records are labeled and not mixed into growth comparisons; see [scope and measurement](DiskHog/docs/DAILY_RECORDING.md#scope-and-measurement).
- Daily comparisons default to the previous comparable day. To compare two scans on the same day, scan before a build or installation, click **固定起点**, keep the analysis window open, then scan again. **清除起点** returns to the selected history view. Missing dates stay missing and old JSON remains readable.
- Local JSON in `~/Library/Application Support/DiskHog/` retains 90 days of daily records and at most one latest manual result.
- Use `--ui-testing --ui-testing-growth` for isolated samples of the new interface; these flags do not validate real permissions or login startup.
- From 1.1.0, Sparkle checks for updates every six hours; the menu bar offers manual checks and an opt-out. Installing and restarting requires user confirmation.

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
