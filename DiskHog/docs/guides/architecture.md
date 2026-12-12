# DiskHog Architecture Guide

Daily recording and growth analysis were updated on October 26, 2026. The production flow is documented in [Daily Recording](../DAILY_RECORDING.md). The legacy view-model flows below remain for previews and regression coverage. Source paths in the module map are relative to `DiskHog/DiskHog/`.

## System Overview

DiskHog is a menu bar macOS application that combines:

- a permission-gated scanner for the home directory and `/Applications`, with opt-in system `/Library` and per-user Darwin cache and temporary roots
- a lightweight persistence layer for daily snapshots
- a statistics screen that converts snapshots into chart-ready series
- activity-driven daily recording, with a one-minute date check and optional login startup

The codebase follows an MVVM-style split with a lightweight app-level dependency bundle shared across the scheduler and the primary screens.

## Module Map

### App Shell

- `DiskHogApp.swift`
  - `DiskHogApp` owns `AppBootstrap` through `@StateObject` and renders the menu bar scene
  - `AppBootstrap` creates shared `AppDependencies`, owns and starts `SnapshotScheduler`, and records initialization errors
  - `AppDependencies` shares scan and chart services plus storage through `SnapshotStoring`; `makeDefault()` uses JSON storage and `makePreview()` uses in-memory storage
  - initialization failure renders `StartupErrorView` instead of silently substituting preview storage
  - UI-test mode opens a regular window with in-memory storage and no automatic scheduling; `--ui-testing-menu-bar` retains the native menu-bar entry instead of opening that window; the XCTest host uses the same isolated bootstrap policy

### Application Updates

`DiskHogApp` owns one `UpdateService` for the app lifetime, separate from storage/bootstrap so updates are available at the permission gate or after storage initialization failure. `UpdateControls` observes availability and user preferences. `SparkleUpdateDriver` wraps the pinned Sparkle controller and forwards callbacks to the main actor; background update notices appear in the menu bar without stealing focus. Updater creation is suppressed in tests, previews, and smoke mode. Update installation uses Sparkle's signed feed/archive checks and requires user confirmation. See [Automatic Updates](../AUTO_UPDATES.md).

### Production Growth Analysis

`AppDependencies.makeDefault()` creates one `SnapshotScheduler` with a `UsageCaptureService` and login settings adapter. `AppDependencies` also owns a separate `VolumeCapacityMonitor`. The menu panel and analysis window refresh it on presentation and while visible. It reads volume metadata independently of capture, daily scheduling, and snapshot storage. The menu bar presents `MenuRecordingSummary`; the resizable analysis window presents `GrowthWorkspace` (`Views/GrowthDashboardView.swift`) composed of `GrowthOverview` (`Views/GrowthOverviewView.swift`), `CulpritRowButton`/`UsageDetailView` (`Views/GrowthCulpritViews.swift`), `GrowthDirectoryBrowser` (`Views/GrowthDirectoryBrowserView.swift`), `RecordingSettingsView` (`Views/RecordingSettingsView.swift`), and shared controls (`Views/GrowthComponents.swift`) through the existing permission gate. `UsageAnalysisService` captures aggregates while `SpaceAttributionEngine` (`Services/SpaceAttributionEngine.swift`), `SpaceAttributionClassifier` (`Services/SpaceAttributionRules.swift`), and domain models (`Models/SpaceAttribution.swift`) retroactively resolve disjoint 4-category culprits, hotspot chains, multi-day comparison windows, growth streaks, and the hierarchical `DirectoryDeltaNode` tree over persisted snapshots. Closing a view does not cancel this shared capture. Test bootstrap never starts it.

`SnapshotScheduler` owns `GrowthAlerts`. After an automatic save, the service loads the preceding automatic snapshot if any watches exist and the two records are comparable. It computes changes off the main actor and persists the latest hit per watch in user defaults. The menu and analysis window share this state through `Views/GrowthAlertViews.swift`.

`UsageAnalysisService` stores optional DerivedData workspace paths in full records. `SpaceAttributionEngine` groups them within Xcode's existing allocation. `GrowthCSV` uses the overview's sorted rows before the display limit. `CapacityForecast` only needs volume readings and comparison metadata from snapshot summaries.

The former disk-usage and statistics screens below are retained for legacy previews/tests. Production uses the growth workspace; `--ui-testing-growth` exercises it with isolated samples.

For an explicit same-day comparison, `SpaceInsightsCoordinator` reads one complete snapshot by ID before pinning it. It owns that record only for the open analysis window, so replacement of `latest_manual.json` cannot erase the starting measurement. `ComparisonWindow.pinned` checks identity, time order and measurement compatibility independently of the automatic history list. The report cache distinguishes comparison modes even when baseline IDs coincide. Clearing the pin or closing the window releases it. Missing detail during loading produces a retryable error.

`SpaceAttributionEngine` builds one series per ranked item for the chart, growth streak and `RecentGrowth` classification. `StorageService.includesInShallowIndex` defines which directory keys the historical index covers. Missing index data and unmeasured deep paths yield a missing observation. The chart omits those points, and the recent pattern stops at a gap. This work uses the existing in-memory series without additional snapshot reads or changes to persisted JSON.

### Presentation (Legacy Screens)

- `Views/ContentView.swift`
  - switches between onboarding and the main tab shell
  - owns `ContentViewModel`
  - passes shared services into disk usage and statistics screens
- `Views/WelcomeView.swift`
  - explains Full Disk Access and polls for permission changes
- `Views/DiskUsageListView.swift`
  - owns a `DiskUsageViewModel`
  - renders scan progress, cancellation, list navigation, empty states, and refresh
- `Views/StatisticsView.swift`
  - owns a `StatisticsViewModel`
  - renders line and pie chart states

### View Models

- `ContentViewModel`
  - permission state
  - first-launch welcome gating
  - selected tab state
- `DiskUsageViewModel`
  - root scan results
  - directory drill-down path
  - cancellable scan task plus progress/error/warning state
  - snapshot creation after complete scans
- `StatisticsViewModel`
  - persisted snapshot loading
  - chart type selection
  - chart data arrays for line and pie views

### Services

- `PermissionManager`
  - checks TCC database readability
  - falls back to protected directories such as Safari, Mail, and Messages
- `DiskScanService`
  - recursively scans the file system; production explicitly selects allocated file blocks, while legacy fixtures use logical lengths
  - keeps its synchronous helpers and file manager on the main actor; each detached scan creates its own file manager through a `@Sendable` factory, so file managers are not shared across actors or concurrent scans
  - includes hidden files and directories in scan totals
  - returns `DiskScanReport` coverage metadata for skipped paths
  - uses a five-minute in-memory cache shared by the app shell and disk-usage screen; entries are reused only for the same display depth and complete coverage
  - stops deep recursion at `maxDepth` and computes directory totals when needed
  - records enumeration errors below the display-depth boundary and counts symbolic links without following their targets, including broken links
- `StorageService`
  - implements `SnapshotStoring`, alongside `InMemoryStorageService` in the same source file
  - persists snapshots as JSON files in Application Support
  - accepts an explicit storage directory for test fixtures
  - loads all snapshots and sorts by date descending
  - reports an error when existing history is wholly unreadable; mixed valid and invalid files retain readable history
  - deletes snapshots older than 90 days using their actual file URLs, including after a time-zone change
- `ChartDataService`
  - converts snapshots into time-series points
  - groups top items into categories for pie-chart display
- `SnapshotScheduler`
  - production checks at launch and activity events; a one-minute timer checks the date without repeatedly scanning
  - owns one task per check, coalesces overlapping requests, and cancels in-flight work on stop
  - production delegates complete captures to `UsageCaptureService`; the legacy injected-scanner path remains for regression tests
  - requires Full Disk Access and skips saving if scan coverage is incomplete
  - rechecks cancellation, permission, date and today's history before saving; manual captures use a separate latest-record file
- `Logger`
  - prints messages to the console; debug output is conditional on the Debug build
  - does not write log files; `cleanOldLogs()` currently only emits a debug message

## End-To-End Flows

### 1. App Launch And Permission Gate

1. `DiskHogApp` creates `AppBootstrap`, which initializes shared dependencies and schedules the scheduler's start on the main queue.
2. If dependency creation throws, bootstrap records the error and the scene displays `StartupErrorView`; no scheduler is started.
3. With valid dependencies, `ContentView` appears and asks `ContentViewModel` to refresh permission state.
4. The initial view-model state keeps the permission gate closed, preventing the scan view from mounting before the first check. `PermissionManager` checks Full Disk Access. Missing permission shows `WelcomeView`, including on subsequent launches; UI-test mode bypasses this gate.
5. Once permission is granted, `ContentView` presents `GrowthWorkspace` when a recorder is available. The legacy shell exposes the disk usage and statistics tabs in its absence. App activation triggers another permission check.

### 2. Disk Usage Scan Flow

1. `DiskUsageListView` triggers `DiskUsageViewModel.startScan()`.
2. `DiskUsageViewModel` asks `DiskScanService` for top-level files and directories in the user's home folder.
3. Each directory is scanned recursively, including hidden items, and converted into a `DiskScanReport` with a `DiskItem` tree plus skipped-path metadata.
4. Results are sorted by size and assigned to `rootItems`.
5. The loading UI can cancel the active scan task for root scans, refresh, and drill-down. A shared task owner rejects concurrent requests and checks cancellation before publishing results; leaving the screen also cancels its scan.
6. A complete root scan creates a `DiskSnapshot` with the top 20 items.
7. If any directory fails or any path is skipped, the UI shows a warning and snapshot persistence is skipped.
8. `StorageService` writes complete snapshot JSON and removes entries older than 90 days. Save and cleanup failures appear as distinct warnings while scan results stay visible.

### 3. Directory Navigation Flow

1. A user taps a directory row.
2. If children are already present, the view model pushes that item onto `currentPath`.
3. If children are absent, `DiskScanService` rescans that directory and then navigation proceeds.
4. Refresh clears the relevant cache entry before rescanning and updates ancestor totals and children, so navigating back retains the refreshed state.

### 4. Statistics Flow

1. `StatisticsView` triggers `StatisticsViewModel.loadStatistics()`.
2. `StorageService` loads all snapshots from disk.
3. `ChartDataService` creates:
   - chronological used-space points for the line chart
   - category totals from the latest snapshot for the pie chart
4. The view switches between chart modes without reloading storage.

### 5. Background Snapshot Flow

1. Normal bootstrap calls `SnapshotScheduler.start(createImmediately: true)`. Production observes activity and checks the date every minute; the legacy test-only default remains an hourly timer.
2. Automatic recording first checks its enabled state and Full Disk Access, then looks for today's automatic baseline. A manual record does not satisfy that requirement.
3. Production freezes the enabled roots at the start of each attempt. It materializes five levels, extends large hotspots up to eight, and totals deeper content. Capture reports ordered per-root states to the scheduler. The overview can display the skipped paths or root error from the current diagnostic without storing an incomplete snapshot.
4. Before saving, the scheduler rechecks cancellation, permission, date and baseline existence. Automatic baselines are immutable for the day; manual results go to `latest_manual.json`. Future-dated history does not block today.
5. Complete scan results are saved and old snapshots are trimmed; partial, empty, or canceled scans are discarded. `stop()` cancels an active check, and completion of an older canceled task cannot clear the task started after a restart.

## Data Model Notes

- `DiskItem` represents a file or directory and can recursively embed `children`.
- New `DiskSnapshot` instances retain only top-level item summaries, dropping `children` to bound serialization and storage cost. Existing JSON with nested children still decodes without migration; it is not rewritten merely by loading it.
- `DiskScanReport` wraps a `DiskItem` tree with skipped-path metadata so callers can distinguish complete and partial scans.
- `DiskSnapshot` keeps the legacy volume/top-item summary and optional `source` and `analysis`. New analysis stores application and directory aggregates, scope, volume and metric metadata; old JSON decodes without those fields.
- `ChartDataPoint` is a view-oriented projection rather than a persistence model.
- `DiskHogError` centralizes user-facing failure text for scan and storage failures.

## Architectural Characteristics

### What Is Cleanly Separated

- Permission checks, scanning, storage, chart shaping, and scheduling live in separate services.
- UI state is kept out of the service layer.
- Unit tests target the service and view-model layers directly.
- UI tests use sample data for the disk usage and statistics screens. Bootstrap uses in-memory storage and leaves automatic scheduling off. Growth samples create an isolated recorder; see [Test Isolation](../TESTING_GUIDE.md#test-isolation). This does not establish real permission or filesystem coverage.

### Important Current Constraints

- The app uses a lightweight dependency bundle rather than a broader environment-based container.
- `DiskUsageListView` and `StatisticsView` still own their view models, but those view models now receive shared services from the app shell.
- Historical statistics intentionally ignore partial scans because incomplete disk totals are not release-quality data.

## Safe Extension Points

- Add new scan heuristics in `DiskScanService` if the result shape is still `DiskItem`.
- Add new historical visualizations by extending `ChartDataService` and `StatisticsViewModel`.
- Add new top-level app state in `ContentViewModel` if it affects tab routing or permission gating.
- Add new manual or automated verification steps under `DiskHog/docs` and `DiskHog/scripts`.

## Risk Areas

- Any change to scan depth or recursion behavior affects performance, snapshot size, and test determinism.
- Any change to scan coverage metadata affects when snapshots are considered safe to persist.
- Any change to permission detection affects onboarding and real-world scan coverage.
- Any change to snapshot format must stay backward-compatible with existing JSON files or provide migration behavior.

### Background history I/O and filesystem boundaries

Production `SnapshotScheduler` awaits `SnapshotStoring.loadHistory` and `saveAndPrune`, holding only lightweight snapshot headers (without full `UsageEntry` arrays or raw `DiskItem` scan trees) while idle in the menu bar. `StorageService` runs these operations off the main actor with per-file `autoreleasepool` draining, serializes access with its synchronous legacy methods, maintains a derived header/shallow-entry cache under the user Caches directory for the default store, and hydrates full snapshot entries on demand when `SpaceInsightsCoordinator` computes an open analysis window (releasing the report cache when the window closes). Refreshes cannot replace newer saved history.

`DiskScanService` prunes descendants on a different filesystem device in both recursive and deep enumeration paths. Such mounts are outside scope rather than scan failures. New captures use a `v3-depth5-same-device` measurement signature so historical captures that could include nested volumes are not interpreted as comparable growth.
