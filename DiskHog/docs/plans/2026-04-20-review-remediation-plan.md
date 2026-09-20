# 2026-04-20 DiskHog Review Remediation Plan

> Status: historical remediation record (reviewed 2026-09-20). Follow-up dates and results below are retained as recorded, not rerun for this review. The remaining release work is tracked in the [distribution plan](./2026-04-29-release-distribution-pipeline.md); current verification commands are in the [Testing Guide](../TESTING_GUIDE.md). This plan is not a checklist for unrelated tasks.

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

- Closed on 2026-07-31: `DiskHogUITests` now validates launch, tab entry, disk list display, directory navigation, back navigation, refresh, statistics entry, chart type switching, empty statistics, and launch performance with no `XCTSkip` coverage gaps.
- Service and view-model behavior remains covered by focused unit tests in `DiskUsageViewModelTests`, `StatisticsViewModelTests`, `ChartDataServiceTests`, and storage/permission test suites.

## Completed Follow-up

- Completed on 2026-04-20:
  - `DiskUsageViewModelTests` now use a mock scan service for state-machine coverage instead of scanning the real home directory.
  - Sample-data behavior used by UI-test mode is covered in both `DiskUsageViewModelTests` and `StatisticsViewModelTests`.
  - `PermissionManagerTests` cover TCC-based detection, protected-directory fallback, and first-launch state handling.
  - `DiskUsageViewModelTests` now cover root refresh and current-path refresh behavior without relying on XCUI.
- Completed on 2026-07-31:
  - `ContentView` no longer applies accessibility identifiers to the entire disk usage/statistics subtrees, which lets child controls expose stable identifiers in the macOS UI runner.
  - `DiskHogUITests` now exercises deterministic sample-data UI workflows instead of skipping content-level assertions.
  - `DiskUsageViewModelTests` covers duplicate directory-navigation protection used by SwiftUI row tap handling.

## UI Coverage Matrix

| Behavior | XCUI coverage | Supporting unit coverage |
|---|---|---|
| Disk usage list display | `testDiskUsageListDisplay` | `testLoadSampleDataForUITests_PopulatesExpectedRootItems` |
| Directory navigation | `testDirectoryNavigation` | `testNavigateToItem_WithDirectory_UpdatesCurrentPath`, `testNavigateToItem_WithSampleDirectoryChildren_NavigatesWithoutRescan`, `testNavigateToItem_WithSameDirectoryTwice_DoesNotDuplicateCurrentPath` |
| Back navigation | `testNavigateBack` | `testNavigateBack_RemovesLastPathComponent`, `testNavigateBack_WithEmptyPath_DoesNothing` |
| Refresh | `testRefreshButton` | `testRefreshData_AtRoot_ClearsAllCacheAndReloadsItems`, `testRefreshData_ForCurrentPath_ClearsDirectoryCacheAndReplacesItem` |
| Statistics tab entry | `testSwitchToStatisticsTab` | `ContentViewModelTests.testInit_WithStartInStatistics_SelectsStatisticsTab`, `testSelectTab_UpdatesSelectedTab` |
| Chart type switching | `testChartTypeSwitcherExists`, `testSwitchChartType` | `StatisticsViewModelTests.testSwitchChartType_ToLine_UpdatesSelectedType`, `testSwitchChartType_ToPie_UpdatesSelectedType` |
| Empty statistics | `testEmptyStateDisplay` | `StatisticsViewModelTests.testLoadStatistics_WithNoSnapshots_ReturnsEmptyData` |
