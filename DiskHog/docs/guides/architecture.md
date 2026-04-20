# DiskHog Architecture Guide

This guide documents the current application architecture as implemented on April 20, 2026.

## System Overview

DiskHog is a menu bar macOS application that combines:

- a permission-gated disk scanner for the current user's home directory
- a lightweight persistence layer for daily snapshots
- a statistics screen that converts snapshots into chart-ready series
- an hourly background check that creates at most one snapshot per day

The codebase follows an MVVM-style split, but dependency ownership is intentionally lightweight rather than fully centralized.

## Module Map

### App Shell

- `DiskHogApp.swift`
  - creates `StorageService`
  - creates `DiskScanService`
  - creates and starts `SnapshotScheduler`
  - renders `ContentView` inside `MenuBarExtra`

### Presentation

- `Views/ContentView.swift`
  - switches between onboarding and the main tab shell
  - owns `ContentViewModel`
- `Views/WelcomeView.swift`
  - explains Full Disk Access and polls for permission changes
- `Views/DiskUsageListView.swift`
  - owns a `DiskUsageViewModel`
  - renders scan progress, list navigation, empty states, and refresh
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
  - progress/error state
  - snapshot creation after successful scans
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
  - uses a five-minute in-memory cache per service instance
  - stops deep recursion at `maxDepth` and computes directory totals when needed
- `StorageService`
  - persists snapshots as JSON files in Application Support
  - loads all snapshots and sorts by date descending
  - deletes snapshots older than 90 days
- `ChartDataService`
  - converts snapshots into time-series points
  - groups top items into categories for pie-chart display
- `SnapshotScheduler`
  - checks hourly whether today's snapshot already exists
  - creates a snapshot by scanning top-level home-directory folders

## End-To-End Flows

### 1. App Launch And Permission Gate

1. `DiskHogApp` initializes storage, scanning, and scheduler dependencies.
2. `ContentView` appears and asks `ContentViewModel` to refresh permission state.
3. `PermissionManager` decides whether Full Disk Access is available.
4. If permission is missing and this is effectively first launch, `WelcomeView` is shown.
5. Once permission is granted, the main shell exposes the disk usage and statistics tabs.

### 2. Disk Usage Scan Flow

1. `DiskUsageListView` triggers `DiskUsageViewModel.startScan()`.
2. `DiskUsageViewModel` asks `DiskScanService` for top-level directories in the user's home folder.
3. Each directory is scanned recursively and converted into a `DiskItem` tree.
4. Results are sorted by size and assigned to `rootItems`.
5. A successful root scan creates a `DiskSnapshot` with the top 20 items.
6. `StorageService` writes the snapshot JSON and removes entries older than 90 days.

### 3. Directory Navigation Flow

1. A user taps a directory row.
2. If children are already present, the view model pushes that item onto `currentPath`.
3. If children are absent, `DiskScanService` rescans that directory and then navigation proceeds.
4. Refresh clears the relevant cache entry before rescanning.

### 4. Statistics Flow

1. `StatisticsView` triggers `StatisticsViewModel.loadStatistics()`.
2. `StorageService` loads all snapshots from disk.
3. `ChartDataService` creates:
   - chronological used-space points for the line chart
   - category totals from the latest snapshot for the pie chart
4. The view switches between chart modes without reloading storage.

### 5. Background Snapshot Flow

1. `SnapshotScheduler.start()` runs immediately and then every hour.
2. The scheduler checks whether a snapshot for the current day already exists.
3. If not, it scans top-level directories with a shallower depth than the interactive screen.
4. The resulting snapshot is saved and old snapshots are trimmed.

## Data Model Notes

- `DiskItem` represents a file or directory and can recursively embed `children`.
- `DiskSnapshot` stores a point-in-time disk summary plus the top 20 largest items.
- `ChartDataPoint` is a view-oriented projection rather than a persistence model.
- `DiskHogError` centralizes user-facing failure text for scan and storage failures.

## Architectural Characteristics

### What Is Cleanly Separated

- Permission checks, scanning, storage, chart shaping, and scheduling live in separate services.
- UI state is kept out of the service layer.
- Unit tests target the service and view-model layers directly.

### Important Current Constraints

- The scheduler, disk usage screen, and statistics screen do not share a single dependency container.
- `DiskUsageListView` and `StatisticsView` instantiate their own services with `try! StorageService()`.
- Because `DiskScanService` caches per instance, scan caches are local to the view that owns them.
- UI tests intentionally skip some flaky content-level assertions and rely on deterministic sample data.

Those are not necessarily bugs, but they are part of the real architecture and should be kept in mind when extending the app.

## Safe Extension Points

- Add new scan heuristics in `DiskScanService` if the result shape is still `DiskItem`.
- Add new historical visualizations by extending `ChartDataService` and `StatisticsViewModel`.
- Add new top-level app state in `ContentViewModel` if it affects tab routing or permission gating.
- Add new manual or automated verification steps under `DiskHog/docs` and `DiskHog/scripts`.

## Risk Areas

- Any change to scan depth or recursion behavior affects performance, snapshot size, and test determinism.
- Any change to permission detection affects onboarding and real-world scan coverage.
- Any change to snapshot format must stay backward-compatible with existing JSON files or provide migration behavior.
