# Growth analysis verification · 2026-12-12

Source commit `18b866cd641c8ac433f83e35e3e53f7ea5a2614a` on macOS 27.2.1 (arm64), Xcode 27.2 (27B52), Sparkle 2.10.0. The isolated build used the same app, unit test, UI test and project files as this commit. File comparisons verified them before commit.

## Debug build and XCTest

The Debug build succeeded. Xcode warned about skipped App Intents metadata and a macOS 13 test target linking XCTest libraries built for macOS 14. The standard test launcher stalled. The six classes below ran directly with the built XCTest bundle. All 88 cases passed.

From the repository root with the pinned packages available, the equivalent commands are

```bash
xcodebuild -project DiskHog/DiskHog.xcodeproj -scheme DiskHog -destination 'platform=macOS,arch=arm64' -derivedDataPath "$PWD/Build" -disableAutomaticPackageResolution -skipPackageUpdates build-for-testing
app="$PWD/Build/Build/Products/Debug/DiskHog.app/Contents"
dev=/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/Library
testtool=$(xcrun -f xctest)
for suite in GrowthAlertTests ProjectAttributionTests GrowthAnalysisTests GrowthExportTests CapacityForecastTests StorageServiceTests
do
  DYLD_INSERT_LIBRARIES="$app/MacOS/DiskHog.debug.dylib" DYLD_FRAMEWORK_PATH="$app/Frameworks:$dev/Frameworks" DYLD_LIBRARY_PATH="$app/MacOS:$dev/usr/lib" LLVM_PROFILE_FILE="$TMPDIR/DiskHog-%p.profraw" "$testtool" -XCTest "DiskHogTests.$suite" "$app/PlugIns/DiskHogTests.xctest" || exit 1
done
```

The deep-directory regression first reproduced a false 21 MB alert when only a sibling existed in the prior hotspot list. After the fix, that comparison produced no alert. The next pair of measured records triggered at exactly 10 MB.

## Interface checks and limits

The XCUITest run for project history and directory settings timed out after 150 seconds without a case result. Separate macOS accessibility checks used the built app with `--ui-testing --ui-testing-growth --ui-testing-growth-projects --ui-testing-minimum-width`. Visual inspection confirmed the five-day estimate to 20 GB, the CSV control, two separate Xcode projects and a 100% Library share. The checks added, reopened and removed an Xcode watch and saved a directory watch in the inbox.

CSV content was exercised in memory. Native save-panel completion, notification delivery, real Full Disk Access and real-world forecast accuracy remain unverified. The rolling forecast tests use simulated records.

## Log excerpts and SHA-256

```text
build.log  140fe18daa54cd9326893e2f15390f8475fc17bd32bd8941e833c6a0b109c629
** TEST BUILD SUCCEEDED **
CapacityForecastTests.log  56de389b15ffbc0f10f17d511424bf161eb25075f0555ab1135aced12b9059b6
Executed 6 tests, with 0 failures (0 unexpected) in 0.024 (0.035) seconds
GrowthAlertTests.log  33a1724b235fbe39ab9dac97014011915bf54e14054d63557e2902d66e6a1429
Executed 4 tests, with 0 failures (0 unexpected) in 1.732 (1.772) seconds
GrowthAnalysisTests.log  09bfc8d53bcd8f9b84f765e0289cac9e8240f5e892db3846ee1fb69880048ba0
Executed 37 tests, with 0 failures (0 unexpected) in 8.626 (8.801) seconds
GrowthExportTests.log  f140d97961c04eaadb8ed79d676b3ddac9761e683e81a7c71d191076adfffdc5
Executed 5 tests, with 0 failures (0 unexpected) in 0.127 (0.143) seconds
ProjectAttributionTests.log  3064a3fbffe78792b8c4d82886cd04e1aab970c1e473bcb907221474c3fe3433
Executed 4 tests, with 0 failures (0 unexpected) in 1.224 (1.240) seconds
StorageServiceTests.log  d2ab8c29d27d4d5c6fba8d8c06e81edda22ea822fca93ff6fe5884c18a1c3622
Executed 32 tests, with 0 failures (0 unexpected) in 4.554 (4.732) seconds
ui.log  3b669196bf6e2d063f27c59f346dc72b4dd275822c5e28d7f94726d3ab17e6dc
** BUILD INTERRUPTED **
check.log  7c8c602e7a0a1eec7f6580363eea117e8792b784e4b613c28c9fec8ed9588d9d
Subscribe, reopen, remove OK
check_directory.log  92ff75a0706fb49242b9c45ac78a6d50fdaf29f2d8b6c4b8166dc56453ba3934
Directory OK
```

## Integrated UI rerun · 2026-12-12

The same Swift source and project files passed a fresh Debug build for testing. The following three cases passed on the native macOS runner with zero failures in 50.26 seconds. The growth-rate test also covers the earlier P0 test interruption. A separate accessibility check opened and cancelled the CSV save sheet and confirmed the directory subscription appeared in the inbox.

```bash
xcodebuild test-without-building -project DiskHog/DiskHog.xcodeproj -scheme DiskHog \
  -destination 'platform=macOS,arch=arm64' -parallel-testing-enabled NO \
  -only-testing:DiskHogUITests/DiskHogUITests/testGrowthRateSortAndDailyChangeUseSelectedBaseline \
  -only-testing:DiskHogUITests/DiskHogUITests/testGrowthDirectoryAndRecordingSettings \
  -only-testing:DiskHogUITests/DiskHogUITests/testProjectHistoryForecastAndGrowthWatch
```

```text
UI rerun SHA-256  c6b790f919e3ef3c4ce6bd366e4d0eb31e6fce90973145ce1185e8da2dcb76b2
Executed 3 tests, with 0 failures (0 unexpected) in 50.256 (50.264) seconds
** TEST EXECUTE SUCCEEDED **
```
