# DiskHog Architecture Guide

This guide describes the implementation checked on September 20, 2026. Source paths in the module map are relative to `DiskHog/DiskHog/`.

## System Overview

DiskHog is a menu bar macOS application that combines:

- a permission-gated disk scanner for the current user's home directory
- a lightweight persistence layer for daily snapshots
- a statistics screen that converts snapshots into chart-ready series
- an hourly background check that creates at most one snapshot per day

The codebase follows an MVVM-style split with a lightweight app-level dependency bundle shared across the scheduler and the primary screens.

## Module Map

### App Shell

- `DiskHogApp.swift`
  - `DiskHogApp` owns `AppBootstrap` through `@StateObject` and renders the menu bar scene
  - `AppBootstrap` creates shared `AppDependencies`, owns and starts `SnapshotScheduler`, and records initialization errors
  - `AppDependencies` shares scan and chart services plus storage through `SnapshotStoring`; `makeDefault()` uses JSON storage and `makePreview()` uses in-memory storage
  - initialization failure renders `StartupErrorView` instead of silently substituting preview storage
  - UI-test mode opens a regular window with in-memory storage and no scheduler; `--ui-testing-menu-bar` retains the native menu-bar entry instead of opening that window; the XCTest host uses the same isolated bootstrap policy

### Presentation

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
  - recursively scans the file system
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
  - checks hourly whether today's snapshot already exists
  - owns one task per check, coalesces overlapping requests, and cancels in-flight work on stop
  - creates a snapshot by scanning top-level home-directory files and folders
  - requires Full Disk Access and skips saving if scan coverage is incomplete
  - rechecks cancellation, permission, and today's history before saving, so a background scan does not overwrite a newer foreground snapshot
- `Logger`
  - prints messages to the console; debug output is conditional on the Debug build
  - does not write log files; `cleanOldLogs()` currently only emits a debug message

## End-To-End Flows

### 1. App Launch And Permission Gate

1. `DiskHogApp` creates `AppBootstrap`, which initializes shared dependencies and schedules the scheduler's start on the main queue.
2. If dependency creation throws, bootstrap records the error and the scene displays `StartupErrorView`; no scheduler is started.
3. With valid dependencies, `ContentView` appears and asks `ContentViewModel` to refresh permission state.
4. The initial view-model state keeps the permission gate closed, preventing the scan view from mounting before the first check. `PermissionManager` checks Full Disk Access. Missing permission shows `WelcomeView`, including on subsequent launches; UI-test mode bypasses this gate.
5. Once permission is granted, the main shell exposes the disk usage and statistics tabs. App activation triggers another permission check.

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

1. `SnapshotScheduler.start()` schedules an hourly check. Its default `createImmediately` is false, so normal bootstrap does not immediately create a background snapshot.
2. The scheduler first verifies Full Disk Access, then checks whether a snapshot for the current day already exists.
3. If not, it scans top-level files and directories with a shallower depth than the interactive screen.
4. Before saving, the scheduler rechecks cancellation, permission, and whether a foreground scan has already saved today's snapshot. It searches all history for today's date rather than relying on the latest entry, which could be future-dated after a clock change.
5. Complete scan results are saved and old snapshots are trimmed; partial, empty, or canceled scans are discarded. `stop()` cancels an active check, and completion of an older canceled task cannot clear the task started after a restart.

## Data Model Notes

- `DiskItem` represents a file or directory and can recursively embed `children`.
- New `DiskSnapshot` instances retain only top-level item summaries, dropping `children` to bound serialization and storage cost. Existing JSON with nested children still decodes without migration; it is not rewritten merely by loading it.
- `DiskScanReport` wraps a `DiskItem` tree with skipped-path metadata so callers can distinguish complete and partial scans.
- `DiskSnapshot` stores a point-in-time disk summary plus the top 20 largest items.
- `ChartDataPoint` is a view-oriented projection rather than a persistence model.
- `DiskHogError` centralizes user-facing failure text for scan and storage failures.

## Architectural Characteristics

### What Is Cleanly Separated

- Permission checks, scanning, storage, chart shaping, and scheduling live in separate services.
- UI state is kept out of the service layer.
- Unit tests target the service and view-model layers directly.
- UI tests use sample data for the disk usage and statistics screens. Bootstrap uses in-memory storage and does not create the scheduler; see [Test Isolation](../TESTING_GUIDE.md#test-isolation). This does not establish real permission or filesystem coverage.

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
