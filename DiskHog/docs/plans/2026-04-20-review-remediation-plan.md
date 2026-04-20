# 2026-04-20 DiskHog Review Remediation Plan

## Goal

Bring the current MVP closer to a reliable, testable macOS utility by addressing the five review findings around permissions, scan responsiveness, UI tests, storage isolation, and assets.

## Scope

1. Permission model
   - Treat DiskHog as a direct-distribution utility.
   - Remove App Sandbox entitlements so Full Disk Access can apply to the real filesystem.
   - Keep the first-run Full Disk Access guidance.

2. Scan execution
   - Keep UI-facing progress state on the main actor.
   - Move recursive filesystem traversal and directory size calculation off the main actor.
   - Keep cache mutation serialized on the UI-facing service.

3. UI tests
   - Add a UI-test launch mode that opens a normal window instead of only a menu bar extra.
   - Bypass first-run permission UI in test mode.
   - Use deterministic sample data in the disk usage view during UI tests.
   - Replace fragile sleeps and symbol-name queries with accessibility identifiers and waits.

4. Storage tests
   - Add a testable StorageService initializer that accepts an explicit directory.
   - Update unit tests to use isolated temporary directories.
   - Remove assumptions about shared Application Support state.

5. Assets and scripts
   - Add real app icon and menu bar image files.
   - Update asset catalog metadata to reference existing files.
   - Fix build verification script paths after scripts moved under `scripts/`.

## Verification

- Run unit tests with `xcodebuild test -only-testing:DiskHogTests`.
- Run UI tests with `xcodebuild test -only-testing:DiskHogUITests`.
- Run Release build with `xcodebuild build -configuration Release`.
- Run `scripts/verify-build-config.sh` from the project root.

## Remaining Release Work

- Configure Developer ID signing for distribution.
- Notarize and staple the final DMG.
- Manually verify Full Disk Access behavior on a clean macOS account.

## Residual Test Gap

- `DiskHogUITests` now validates app launch, top-level test window availability, tab entry presence, and launch performance.
- Content-area interactions inside the SwiftUI macOS test window remain unstable under the current UI runner, so several UI tests are intentionally marked `XCTSkip`.
- Statistics behavior remains covered by unit tests in `StatisticsViewModelTests` and `ChartDataServiceTests`.

## Next Step

- Replace part of the skipped XCUI content coverage with deterministic ViewModel-level tests for sample data loading and state reset behavior.
- Completed on 2026-04-20:
  - `DiskUsageViewModelTests` now use a mock scan service for state-machine coverage instead of scanning the real home directory.
  - Sample-data behavior used by UI-test mode is covered in both `DiskUsageViewModelTests` and `StatisticsViewModelTests`.
  - `PermissionManagerTests` cover TCC-based detection, protected-directory fallback, and first-launch state handling.
  - `DiskUsageViewModelTests` now cover root refresh and current-path refresh behavior without relying on XCUI.

## UI Skip Replacement Matrix

| Skipped XCUI behavior | Replacement coverage | Notes |
|---|---|---|
| `testDiskUsageListDisplay` | `DiskUsageViewModelTests.testLoadSampleDataForUITests_PopulatesExpectedRootItems` | Confirms stable sample data used by UI-test mode populates root content. |
| `testDirectoryNavigation` | `DiskUsageViewModelTests.testNavigateToItem_WithDirectory_UpdatesCurrentPath`, `testNavigateToItem_WithSampleDirectoryChildren_NavigatesWithoutRescan` | Covers directory navigation state changes without depending on accessibility hit-testing. |
| `testNavigateBack` | `DiskUsageViewModelTests.testNavigateBack_RemovesLastPathComponent`, `testNavigateBack_WithEmptyPath_DoesNothing` | Covers back navigation semantics directly at ViewModel level. |
| `testRefreshButton` | `DiskUsageViewModelTests.testRefreshData_AtRoot_ClearsAllCacheAndReloadsItems`, `testRefreshData_ForCurrentPath_ClearsDirectoryCacheAndReplacesItem` | Covers both root refresh and current-directory refresh behavior. |
| `testChartTypeSwitcherExists` | `StatisticsViewModelTests.testInitialState` | Verifies statistics state defaults to `.line`; actual segmented control presence remains a view-layer gap. |
| `testSwitchChartType` | `StatisticsViewModelTests.testSwitchChartType_ToLine_UpdatesSelectedType`, `testSwitchChartType_ToPie_UpdatesSelectedType` | Covers chart mode transitions at state level. |
| `testEmptyStateDisplay` | `StatisticsViewModelTests.testLoadStatistics_WithNoSnapshots_ReturnsEmptyData` | Covers the no-data condition that drives the empty state. |
| `testSwitchToStatisticsTab` | Partial only: `StatisticsViewModelTests.testLoadSampleDataForUITests_PopulatesSnapshotsAndChartData` | Data readiness is covered, but tab-to-view wiring inside `ContentView` is still only lightly validated by top-level XCUI tab presence. |

## Remaining UI Wiring Risk

- `ContentView` tab-button interaction still lacks a reliable automated assertion that the statistics pane becomes visible after selection under the current macOS UI runner.
- If deeper UI confidence is required, the next clean route is introducing a small testable state object for tab selection rather than pushing further on brittle XCUI content-tree assertions.
