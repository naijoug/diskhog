# DiskHog Testing Guide

Run commands from the repository root. Use development checks for the affected behavior; the manual release procedures below apply when preparing a distribution build or changing the behavior they cover.

## Development Verification

| Change | Default checks | Expand when |
|---|---|---|
| Documentation | Local links and anchors, repository paths, command targets, `CLAUDE.md` symlink, and `git diff --check` | An affected command or implementation needs verification beyond static inspection |
| Services or view models | Affected XCTest classes and meaningful regression cases for changed behavior | Shared interfaces or behavior affect other callers |
| UI interaction | Debug build, affected UI tests, and visual inspection of changed states | Navigation or shared UI changes affect more screens |
| Startup or dependency creation | `ContentViewModelTests` bootstrap cases and app startup smoke test | Changes also affect permission gating, storage, or scheduler behavior |
| Build settings, packaging, or permissions | Relevant build/script checks and affected manual release scenarios | Preparing a public release requires the distribution checklist and clean-account validation |

Fix failures caused by the requested change and rerun affected checks. Once those pass, broaden or repeat verification only for new changes, failures, or unresolved impacts. Report executed checks and outcomes separately from skipped checks or historical results.

### Preserve Verification Evidence

For milestone checks, keep a dated report under `docs/validation/` with the command, environment, test counts, compiler diagnostics, source hashes, and remaining acceptance gaps. Preserve concise test-result excerpts alongside it; `/tmp` logs and `.xcresult` paths alone are not durable evidence. Record full-log hashes when keeping excerpts, and distinguish an existing package from newly tested source. See the [September 22 review fixes](./validation/2026-09-22-review-fixes.md) for an example. Full logs and result bundles can stay outside Git.

### Test Commands

Focused scan-service regression tests:

```bash
xcodebuild test \
  -project DiskHog/DiskHog.xcodeproj \
  -scheme DiskHog \
  -destination 'platform=macOS' \
  -only-testing:DiskHogTests/DiskScanServiceTests
```

Unit-test target:

```bash
xcodebuild test \
  -project DiskHog/DiskHog.xcodeproj \
  -scheme DiskHog \
  -destination 'platform=macOS' \
  -only-testing:DiskHogTests
```

UI-test target (requires a usable macOS GUI and XCTest automation):

```bash
xcodebuild test \
  -project DiskHog/DiskHog.xcodeproj \
  -scheme DiskHog \
  -destination 'platform=macOS' \
  -only-testing:DiskHogUITests
```

Both targets are included in the shared scheme. Run the full suite when the scope requires it:

```bash
xcodebuild test \
  -project DiskHog/DiskHog.xcodeproj \
  -scheme DiskHog \
  -destination 'platform=macOS'
```

Find the relevant cases in these existing classes:

| Behavior | Test classes in `DiskHog/DiskHogTests/` |
|---|---|
| Scan coverage, cancellation, cache, navigation, and partial-scan handling | `DiskScanServiceTests`, `DiskUsageViewModelTests` |
| Storage, retention, and scheduler | `StorageServiceTests` (includes scheduler cases) |
| Daily capture, attribution, stable deltas, baseline/manual persistence, login settings | `GrowthAnalysisTests` |
| Automatic growth watches, Xcode projects, CSV and directory shares, volume forecasts | `GrowthAlertTests`, `ProjectAttributionTests`, `GrowthExportTests`, `CapacityForecastTests` |
| Chart shaping and statistics state | `ChartDataServiceTests`, `StatisticsViewModelTests` |
| Permission detection and onboarding | `PermissionManagerTests`, `ContentViewModelTests` |
| Bootstrap success and initialization failure | `ContentViewModelTests` (includes `testAppBootstrap_...` cases) |

### Update And Release Regression Checks

For the opt-in real installation acceptance of the immutable 1.1.0 candidate, run `./DiskHog/scripts/acceptance/verify-1.1.0.sh <candidate-directory>`. It installs a temporary signed lower-version fixture through the real Sparkle engine and briefly creates a uniquely named history fixture in actual Application Support, then removes only that unchanged fixture. It does not replace an `/Applications` installation. See the [October 26 live-upgrade record](./validation/2026-10-26-live-upgrade.md) for exact coverage, source pinning, and public-feed verification.

`UpdateServiceTests` covers fail-closed configuration, test-mode isolation, readiness/preference observation, startup errors, and signed-feed installation policy. The native menu-bar UI case also asserts that its update button exists and is disabled in sample-data mode. `python3 DiskHog/scripts/test-release-assets.py` checks candidate tampering, feed mismatches, unsafe checksum manifests, account routing and refusal to overwrite published versions. See [Automatic Updates](./AUTO_UPDATES.md) for real upgrade acceptance, which these tests do not replace.

### Test Isolation

- Storage and scan unit fixtures use explicit temporary directories; permission fixtures use a temporary home and a dedicated `UserDefaults` suite. View-model scan tests use a mock scan service. Preserve these fixture boundaries when adding cases.
- `DiskHogTests` uses the app executable as `TEST_HOST`. `AppBootstrap` detects XCTest through its configuration environment or loaded XCTest class, uses in-memory storage, and does not create the background scheduler. Individual storage tests still inject temporary on-disk storage.
- `--ui-testing` / `DISKHOG_UI_TESTING=1` opens a regular window, bypasses the presentation permission gate, and uses screen sample data. Add `--ui-testing-statistics` to start in statistics and `--ui-testing-empty-statistics` for its empty state.
- Add `--ui-testing-growth` to exercise the production growth workspace with in-memory samples, disabled scan/login controls, and no background recorder. `--ui-testing-empty-statistics` also supplies its empty state. New `testGrowth...` UI tests cover overview/detail, directories/settings, and empty history.
- Add `--ui-testing-growth-pin` to `--ui-testing --ui-testing-growth` for a simulated second scan. In this fixture only, **扫描** replaces the 1 GB manual record with a 3 GB record in memory. `testPinnedScanComparesManualResultsAndRestoresDailyMode` exercises comparison and reset. `GrowthAnalysisTests` also covers real temporary JSON replacement and incompatible measurements.
- Add `--ui-testing-growth-projects` to `--ui-testing --ui-testing-growth` for eleven days of Xcode project and volume readings. `testProjectHistoryForecastAndGrowthWatch` checks the forecast, export control, project list and in-memory watch. `testRecentSpikeFilterFindsEarlierJumpWithFlatLatestComparison` separates steady Xcode growth from a 3 GB jump in Build followed by a flat day. System notification delivery requires a separate manual check.
- Add `--ui-testing-menu-bar` alongside `--ui-testing` to use the real menu-bar scene without creating the extra test window. Storage remains isolated and screens still use sample data; this mode tests the entry point, not Full Disk Access.
- UI-test flags also select in-memory bootstrap storage and disable automatic scheduling. Growth samples create an isolated recorder. Explicit dependency providers in unit tests remain honored, so their caller owns fixture isolation.
- `smoke-launch.sh` uses `DISKHOG_UI_TESTING=1` with the same storage and scheduler isolation. A pass establishes that the process stayed alive for the smoke interval; it does not validate production storage initialization, real scanning, permissions, or full UI behavior.
- Do not delete real Application Support data as test cleanup. UI tests use sample data; real permission and filesystem acceptance must still be run separately.
- Scan regressions exercise actual temporary directories, unreadable descendants at multiple display depths, hidden files, broken symbolic links, and cache invalidation. An injected file manager deletes a listed file just before metadata retrieval to check that accessible siblings survive and the report stays partial. Cancellation regressions cover initial scans, refresh, and drill-down, including late results from a scan service that ignores cancellation.
- Scanner file-manager injection uses a `@Sendable` factory that must return a fresh instance per call. A regression checks that recursive scanning both creates and uses its file manager off the main thread.
- A view-model integration case injects a temporary home into the real scanner and uses real JSON storage: an unreadable deep hidden directory suppresses history, then restored permissions allow a complete scan, persistence, reload, and statistics generation. This is filesystem coverage, not a TCC/Full Disk Access test.
- Scheduler cases await the actual scheduled task and use controlled scan continuations to check cancellation, overlap, restart, permission revocation, and foreground/background write races.
- Storage cases cover nested legacy JSON, compact new snapshots, unreadable history, file/directory collisions, and retention after a process-local time-zone change. No system time-zone setting is changed.
- Background persistence regressions verify off-main-thread history I/O, one history load per save/retention operation, concurrent manual/automatic saves and cancellation before writing. Injected device IDs verify nested mounts are excluded at display depths 0, 1 and 5, including the standalone size calculator, in both logical and allocated modes.
- A 5,000-file hidden-directory fixture verifies exact totals at display depths 0 and 5 and prints elapsed scan time. This is a bounded fixture check, not a large-home-directory or long-running memory benchmark.

### Intel Instruction-Set Check On Apple Silicon

When Rosetta is already available, run the unit target under x86_64 with a separate build directory:

```bash
xcodebuild test \
  -project DiskHog/DiskHog.xcodeproj \
  -scheme DiskHog \
  -destination 'platform=macOS,arch=x86_64' \
  -derivedDataPath /tmp/diskhog-intel-audit \
  -only-testing:DiskHogTests \
  -parallel-testing-enabled NO
```

Record the actual host and architecture. A translated x86_64 pass does not establish compatibility on older macOS releases or physical Intel hardware.

### Startup And Environment Checks

Use [Quick Reference](./QUICK_REFERENCE.md#open-and-run) for a Debug build. To check a Release app's startup without XCTest automation:

```bash
./DiskHog/scripts/build-release.sh
./DiskHog/scripts/smoke-launch.sh
```

If Xcode, GUI automation, signing credentials, or real Full Disk Access are unavailable, report the blocked check and complete independent checks that remain possible. Do not substitute a unit-test or smoke pass for a missing release verification. Signing and packaging instructions are in [Build Configuration](./BUILD_CONFIGURATION.md#release-process).

## Testing the Release Build on a Clean macOS System

The remaining sections are manual release acceptance procedures. Record observations for the actual build and machine; use the [Distribution Checklist](./DISTRIBUTION_CHECKLIST.md) to track release readiness.

### Opt-In Signed-App Acceptance

`DiskHogReleaseAcceptanceTests` is separate from sample-data UI tests and skips by default. It launches the configured application without `--ui-testing`, checks the running bundle path, and terminates that test-owned instance in teardown. The denied-permission case verifies the onboarding controls. The real-home case requires actual Full Disk Access and checks both the scan result and newly written production snapshot JSON. It can therefore update the user's normal daily history and must only be explicitly enabled for release acceptance.

Prepare the UI-test runner with `xcodebuild build-for-testing` using the project, scheme, and macOS destination from [Test Commands](#test-commands). In a copy of the generated `.xctestrun` file, find the `DiskHogUITests` entry under `TestConfigurations` / `TestTargets` and set both:

- `EnvironmentVariables.DISKHOG_RELEASE_ACCEPTANCE_APP` to the absolute signed `.app` path.
- `UITargetAppPath` to that same absolute path, so XCTest launches the candidate rather than its ordinary Debug target.

Keep the copied `.xctestrun` beside the original to preserve `__TESTROOT__` resolution. Run `xcodebuild test-without-building` with that file, the macOS destination, `-parallel-testing-enabled NO`, and `-only-testing:DiskHogUITests/DiskHogReleaseAcceptanceTests`. Close other DiskHog instances first. A skipped or permission-blocked test is not release acceptance, and no permission switches are changed by these tests.

## Prerequisites

- macOS 13.0 (Ventura) or later
- Administrator access to the test system
- The DiskHog DMG file

## Installation Testing

### 1. Mount the DMG

1. Double-click `DiskHog-1.1.0.dmg`
2. A Finder window should open showing:
   - DiskHog.app
   - Applications folder shortcut

**Expected Result:** DMG mounts without errors

### 2. Install the Application

1. Drag `DiskHog.app` to the Applications folder
2. Wait for the copy to complete
3. Eject the DMG

**Expected Result:** Application copies successfully to /Applications

### 3. First Launch

1. Open Applications folder
2. Double-click DiskHog.app
3. For a notarized distribution build, record any Gatekeeper warning as a release failure and investigate signing/notarization. An override used for a local ad-hoc build does not satisfy distribution acceptance.

**Expected Result:** Application launches and menu bar icon appears

## Functional Testing

### Test 1: Menu Bar Icon

**Steps:**
1. Look for the DiskHog icon in the menu bar (top-right of screen)
2. The icon should be visible and use the "externaldrive.fill" symbol

**Expected Result:** ✅ Menu bar icon is visible and properly rendered

### Test 2: Welcome Screen (First Launch)

**Steps:**
1. On first launch, a welcome screen should appear
2. The screen should explain the need for Full Disk Access permission

**Expected Result:** ✅ Welcome screen displays with clear instructions

### Test 3: Permission Request

**Steps:**
1. Click the button to open System Settings
2. Navigate to Privacy & Security > Full Disk Access
3. Enable DiskHog in the list
4. Restart DiskHog if prompted

**Expected Result:** ✅ System Settings opens to correct location

### Test 4: Disk Scanning

**Steps:**
1. Click the menu bar icon
2. The main window should open
3. Disk scanning should start automatically
4. Progress indicator should be visible

**Expected Result:** 
- ✅ Window opens successfully
- ✅ Scanning starts automatically
- ✅ Progress is displayed

### Test 5: Disk Usage List

**Steps:**
1. Wait for initial scan to complete
2. Verify the list shows directories with:
   - Directory/file names
   - File paths
   - Size information
   - Percentage of total space
3. Items should be sorted by size (largest first)

**Expected Result:** 
- ✅ List displays correctly
- ✅ All information is accurate
- ✅ Sorting is correct

### Test 6: Directory Navigation

**Steps:**
1. Click on a directory in the list
2. The view should navigate into that directory
3. Click the back button
4. The view should return to the previous level

**Expected Result:** 
- ✅ Navigation works smoothly
- ✅ Back button functions correctly
- ✅ No crashes or errors

### Test 7: Refresh Functionality

**Steps:**
1. Click the refresh button
2. Scanning should restart
3. Data should update

**Expected Result:** 
- ✅ Refresh triggers new scan
- ✅ Data updates correctly

### Test 8: Statistics View

**Steps:**
1. Switch to the Statistics tab
2. Verify chart displays (may be empty on first day)
3. Try switching between line chart and pie chart views

**Expected Result:** 
- ✅ Statistics view loads
- ✅ Chart type switcher works
- ✅ No errors displayed

### Test 9: Snapshot Creation

**Steps:**
1. Wait for the application to create a daily snapshot
2. Check that snapshot data is saved to:
   `~/Library/Application Support/DiskHog/`

**Expected Result:** 
- ✅ Snapshot files are created
- ✅ Files are in JSON format
- ✅ Data is valid

### Test 10: Error Handling

**Steps:**
1. Try to scan a directory without proper permissions
2. Verify error message is displayed
3. Error should be user-friendly and in Chinese

**Expected Result:** 
- ✅ Errors are caught gracefully
- ✅ Error messages are clear
- ✅ Application doesn't crash

### Test 11: Performance

**Steps:**
1. Scan a large directory (e.g., home folder)
2. Monitor CPU and memory usage
3. Verify UI remains responsive

**Expected Result:** 
- ✅ Scanning completes in reasonable time
- ✅ CPU usage is acceptable
- ✅ Memory usage is reasonable
- ✅ UI doesn't freeze

### Test 12: Application Quit

**Steps:**
1. Quit the application using Cmd+Q or menu
2. Verify it quits cleanly
3. Relaunch the application
4. Verify previous data is preserved

**Expected Result:** 
- ✅ Application quits without errors
- ✅ Relaunches successfully
- ✅ Data persists between sessions

## Accessibility Testing

### Test 13: VoiceOver Support

**Steps:**
1. Enable VoiceOver (Cmd+F5)
2. Navigate through the application
3. Verify all elements are properly labeled

**Expected Result:** 
- ✅ All UI elements are accessible
- ✅ Labels are descriptive
- ✅ Navigation is logical

### Test 14: Keyboard Navigation

**Steps:**
1. Use Tab key to navigate
2. Use arrow keys in lists
3. Use Enter/Space to activate buttons

**Expected Result:** 
- ✅ All controls are keyboard accessible
- ✅ Focus indicators are visible
- ✅ Keyboard shortcuts work

### Test 15: Dynamic Type

**Steps:**
1. Open System Settings > Accessibility > Display
2. Increase text size
3. Verify DiskHog text scales appropriately

**Expected Result:** 
- ✅ Text scales with system settings
- ✅ Layout adapts correctly
- ✅ No text is cut off

## Dark Mode Testing

### Test 16: Dark Mode Appearance

**Steps:**
1. Switch to Dark Mode (System Settings > Appearance)
2. Verify DiskHog adapts correctly
3. Check that all text is readable
4. Verify icons are appropriate for dark background

**Expected Result:** 
- ✅ Dark mode is fully supported
- ✅ All colors are appropriate
- ✅ Contrast is sufficient

## Stress Testing

### Test 17: Large Directory Scan

**Steps:**
1. Scan a directory with thousands of files
2. Monitor performance
3. Verify no crashes or hangs

**Expected Result:** 
- ✅ Handles large directories
- ✅ Performance is acceptable
- ✅ No memory leaks

### Test 18: Long-Running Operation

**Steps:**
1. Leave application running for extended period
2. Verify daily snapshots are created
3. Check for memory leaks

**Expected Result:** 
- ✅ Application remains stable
- ✅ Snapshots created on schedule
- ✅ No memory growth over time

## Uninstallation Testing

### Test 19: Clean Uninstall

**Steps:**
1. Quit DiskHog
2. Delete DiskHog.app from Applications
3. Delete application data:
   - `~/Library/Application Support/DiskHog/`
   - `~/Library/Preferences/com.diskhog.DiskHog.plist`
4. Verify all files are removed

**Expected Result:** 
- ✅ Application uninstalls cleanly
- ✅ No orphaned files remain

## Test Results Template

Use this template to record test results:

```
Test Date: _______________
macOS Version: _______________
DiskHog Version: 1.0
Tester: _______________

| Test # | Test Name | Pass/Fail | Notes |
|--------|-----------|-----------|-------|
| 1 | Menu Bar Icon | ☐ Pass ☐ Fail | |
| 2 | Welcome Screen | ☐ Pass ☐ Fail | |
| 3 | Permission Request | ☐ Pass ☐ Fail | |
| 4 | Disk Scanning | ☐ Pass ☐ Fail | |
| 5 | Disk Usage List | ☐ Pass ☐ Fail | |
| 6 | Directory Navigation | ☐ Pass ☐ Fail | |
| 7 | Refresh Functionality | ☐ Pass ☐ Fail | |
| 8 | Statistics View | ☐ Pass ☐ Fail | |
| 9 | Snapshot Creation | ☐ Pass ☐ Fail | |
| 10 | Error Handling | ☐ Pass ☐ Fail | |
| 11 | Performance | ☐ Pass ☐ Fail | |
| 12 | Application Quit | ☐ Pass ☐ Fail | |
| 13 | VoiceOver Support | ☐ Pass ☐ Fail | |
| 14 | Keyboard Navigation | ☐ Pass ☐ Fail | |
| 15 | Dynamic Type | ☐ Pass ☐ Fail | |
| 16 | Dark Mode | ☐ Pass ☐ Fail | |
| 17 | Large Directory | ☐ Pass ☐ Fail | |
| 18 | Long-Running | ☐ Pass ☐ Fail | |
| 19 | Clean Uninstall | ☐ Pass ☐ Fail | |

Overall Result: ☐ Pass ☐ Fail

Issues Found:
1. _______________________________________________
2. _______________________________________________
3. _______________________________________________
```

## Reporting Issues

If any tests fail, document:
1. Test number and name
2. Steps to reproduce
3. Expected vs actual behavior
4. Screenshots or screen recordings
5. System information (macOS version, hardware)
6. Console logs (if applicable)

## Success Criteria

The build is ready for distribution when:
- ✅ All functional tests pass
- ✅ All accessibility tests pass
- ✅ Performance is acceptable
- ✅ No critical bugs found
- ✅ Application installs and uninstalls cleanly

## Daily Recording Acceptance

See [Daily Recording](DAILY_RECORDING.md). Automated fixtures cover attribution, missing/removed entries, scope compatibility, immutable daily baselines, separate manual results, cancellation, partial scans, date changes and login-adapter errors. Production login registration and real Full Disk Access require a signed installed app and explicit manual verification; UI samples do not establish them. Record actual evidence in `docs/validation/2026-10-26-daily-recording.md`.
