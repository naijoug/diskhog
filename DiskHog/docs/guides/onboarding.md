# DiskHog Onboarding Guide

This guide is for contributors who need to become productive in the repository quickly.

## What You Are Looking At

DiskHog is a macOS menu bar utility with a resizable growth-analysis window. It records complete daily application/directory aggregates for the home directory and `/Applications`, with system `/Library` available as an explicit opt-in. See [Daily Recording](../DAILY_RECORDING.md) for login startup, exact scope and limitations.

The app is intentionally small:

- one Xcode project
- one app target
- one unit-test target
- one UI-test target
- a docs folder that acts as the operational handbook

## Prerequisites

- macOS 13 or later
- Xcode 15 or later
- command-line developer tools installed
- Full Disk Access for realistic local manual testing

## First-Day Setup

1. Open the project:

   ```bash
   open DiskHog/DiskHog.xcodeproj
   ```

2. Confirm the shared scheme exists:

   ```bash
   xcodebuild -list -project DiskHog/DiskHog.xcodeproj
   ```

3. Run the unit-test target as a setup check:

   ```bash
   xcodebuild test \
     -project DiskHog/DiskHog.xcodeproj \
     -scheme DiskHog \
     -destination 'platform=macOS' \
     -only-testing:DiskHogTests
   ```

4. Run UI tests when a usable macOS GUI and XCTest automation are available; see the [Testing Guide](../TESTING_GUIDE.md#test-commands).
5. Launch the app from Xcode and grant Full Disk Access if you need to validate real scanning behavior. Review [Test Isolation](../TESTING_GUIDE.md#test-isolation) before treating app launch as an isolated test.

## Recommended Reading Order

This is an optional orientation for new contributors. For a focused task, use the [task-based documentation map](./README.md) and read the affected code.

1. [Architecture Guide](./architecture.md)
2. [Project Structure](../PROJECT_STRUCTURE.md)
3. `DiskHog/DiskHog/DiskHogApp.swift`
4. `DiskHog/DiskHog/Views/ContentView.swift`
5. `DiskHog/DiskHog/ViewModels/ContentViewModel.swift`
6. `DiskHog/DiskHog/Views/GrowthDashboardView.swift`
7. `DiskHog/DiskHog/Services/SpaceAttributionEngine.swift`
8. `DiskHog/DiskHog/Services/`

That order mirrors the actual runtime flow and keeps you from reading the whole repo bottom-up.

## Mental Model

- `DiskHogApp` owns `AppBootstrap`, which creates shared dependencies, owns the scheduler, and records initialization errors.
- `ContentView` decides whether the user sees onboarding or the main app.
- `GrowthWorkspace` presents the overview, directory tree, watch controls and settings. `DiskUsageListView` and `StatisticsView` remain available for previews and regression tests.
- Services are small and direct, with shared `AppDependencies` and a `SnapshotStoring` persistence interface.

If you keep that model in mind, most files are easy to place.

## Everyday Commands

Use [Quick Reference](../QUICK_REFERENCE.md) for build commands, [Development Verification](../TESTING_GUIDE.md#development-verification) to select checks, and [Build and Packaging](../BUILD_README.md) for release helpers. Run commands from the repository root.

## Testing Notes

- Unit tests cover the main business logic in services and view models.
- UI tests launch with `--ui-testing` to avoid live permission prompts.
- UI tests use deterministic sample data and cover list navigation, refresh, statistics tab switching, chart switching, empty states, and launch performance.
- `DiskHog/scripts/smoke-launch.sh` validates that a built app starts and remains alive without using XCTest automation.
- UI/smoke startup uses in-memory storage and leaves automatic scheduling off. Growth samples create an isolated recorder. Production storage, filesystem coverage, and permissions still need separate acceptance checks. Details are in [Test Isolation](../TESTING_GUIDE.md#test-isolation).
- Scan and snapshot tests should verify hidden-file coverage, partial-scan warnings, and that incomplete scans are not persisted as historical data.
- Manual testing still matters for:
  - Full Disk Access onboarding
  - menu bar presentation
  - large-directory performance
  - chart behavior on a machine with real snapshot history

## Common Workflows

### Change Permission Behavior

- Read `PermissionManager.swift`
- Read `WelcomeView.swift`
- Check `ContentViewModelTests.swift` and `PermissionManagerTests.swift`
- Revisit `PERMISSION_DETECTION.md` and `SANDBOX_AND_PERMISSIONS.md`

### Change Scan Or Navigation Behavior

- Read `DiskUsageViewModel.swift`
- Read `DiskScanService.swift`
- Check `DiskUsageViewModelTests.swift` and `DiskScanServiceTests.swift`
- Manually verify refresh, drill-down, and error states

### Change Charts Or Snapshot Behavior

- Read `StatisticsViewModel.swift`
- Read `ChartDataService.swift`
- Read `StorageService.swift`
- Check `StatisticsViewModelTests.swift`, `ChartDataServiceTests.swift`, and `StorageServiceTests.swift`

## Contributor Guardrails

- Update docs affected by the change; unrelated pages do not need edits. Check commands from the repository root and distinguish maintained guides from historical records.
- Prefer updating tests with behavior changes.
- Do not assume permission-dependent features work the same in UI tests and real app runs.
- Make minimal `project.pbxproj` edits when the task requires source registration or build configuration changes, then verify affected targets.

## Where To Document New Knowledge

- Update `README.md` for top-level workflow or architecture changes.
- Update `DiskHog/docs/guides/architecture.md` for runtime or ownership changes.
- Update `DiskHog/docs/guides/onboarding.md` for setup, commands, or reading-order changes.
- Update topic-specific docs in `DiskHog/docs/` for build, permission, testing, or distribution details.
- Add a status and applicable scope to plans and historical records; see [Documentation Status](./README.md#documentation-status). A completed historical check is not evidence that the current checkout passes.
