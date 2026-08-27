# DiskHog Onboarding Guide

This guide is for contributors who need to become productive in the repository quickly.

## What You Are Looking At

DiskHog is a macOS menu bar utility that scans the current user's home directory, surfaces the largest folders and files, and stores daily snapshots for historical charts.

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

3. Run the test suite once:

   ```bash
   xcodebuild test \
     -project DiskHog/DiskHog.xcodeproj \
     -scheme DiskHog \
     -destination 'platform=macOS'
   ```

4. Launch the app from Xcode and grant Full Disk Access if you need to validate real scanning behavior.

## Recommended Reading Order

1. [Architecture Guide](./architecture.md)
2. [Project Structure](../PROJECT_STRUCTURE.md)
3. `DiskHog/DiskHog/DiskHogApp.swift`
4. `DiskHog/DiskHog/Views/ContentView.swift`
5. `DiskHog/DiskHog/ViewModels/ContentViewModel.swift`
6. `DiskHog/DiskHog/ViewModels/DiskUsageViewModel.swift`
7. `DiskHog/DiskHog/ViewModels/StatisticsViewModel.swift`
8. `DiskHog/DiskHog/Services/`

That order mirrors the actual runtime flow and keeps you from reading the whole repo bottom-up.

## Mental Model

- `DiskHogApp` is the composition root.
- `ContentView` decides whether the user sees onboarding or the main app.
- `DiskUsageListView` handles real-time inspection of the file tree.
- `StatisticsView` handles historical reporting from persisted snapshots.
- Services are small and direct, with a lightweight shared dependency bundle created in `DiskHogApp`.

If you keep that model in mind, most files are easy to place.

## Everyday Commands

### Run in Xcode

- Open `DiskHog/DiskHog.xcodeproj`
- Choose the `DiskHog` scheme
- Press Run

### Command-line build

```bash
xcodebuild \
  -project DiskHog/DiskHog.xcodeproj \
  -scheme DiskHog \
  -configuration Debug \
  -destination 'platform=macOS'
```

### Command-line tests

```bash
xcodebuild test \
  -project DiskHog/DiskHog.xcodeproj \
  -scheme DiskHog \
  -destination 'platform=macOS'
```

### Release helpers

```bash
./DiskHog/scripts/verify-build-config.sh
./DiskHog/scripts/build-release.sh
./DiskHog/scripts/smoke-launch.sh
./DiskHog/scripts/create-dmg.sh
```

## Testing Notes

- Unit tests cover the main business logic in services and view models.
- UI tests launch with `--ui-testing` to avoid live permission prompts.
- UI tests use deterministic sample data and cover list navigation, refresh, statistics tab switching, chart switching, empty states, and launch performance.
- `scripts/smoke-launch.sh` validates that a built app starts and remains alive without using XCTest automation.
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

- Keep docs in sync with code. This repo already had drift between structure docs and actual paths; avoid reintroducing that.
- Prefer updating tests with behavior changes.
- Do not assume permission-dependent features work the same in UI tests and real app runs.
- Avoid hand-editing `project.pbxproj` unless the change genuinely needs project configuration work.

## Where To Document New Knowledge

- Update `README.md` for top-level workflow or architecture changes.
- Update `DiskHog/docs/guides/architecture.md` for runtime or ownership changes.
- Update `DiskHog/docs/guides/onboarding.md` for setup, commands, or reading-order changes.
- Update topic-specific docs in `DiskHog/docs/` for build, permission, testing, or distribution details.
