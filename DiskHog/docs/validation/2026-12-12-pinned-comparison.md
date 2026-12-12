# Same-day comparison verification · 2026-12-12

Tested commit `6efd406f320792a0d2a234c0c8c0effbbcdf2e9d` on arm64 macOS 27.2.1 with Xcode 27.2 (27B52). The feature is local development work after the 1.3.0 candidate. The Debug app and both test targets compiled. Build diagnostics included skipped App Intents metadata and XCTest libraries targeting macOS 14 linked to a macOS 13 test target.

## Checks

The five affected unit suites passed with 60 cases and zero failures. The on-disk test used a temporary JSON store and verified daily baseline preservation, manual record replacement, added and removed directories, CSV bytes and the original timestamp. Other cases cover missing details, incompatible measurements, time order and window close.

The standard launcher stalled. The following commands reproduce the direct XCTest checks from the repository root using the default derived data directory for this checkout.

```bash
xcodebuild -project DiskHog/DiskHog.xcodeproj -scheme DiskHog -destination 'platform=macOS,arch=arm64' -parallel-testing-enabled NO -disableAutomaticPackageResolution build-for-testing
app="$HOME/Library/Developer/Xcode/DerivedData/DiskHog-agwkkczjatmymlgwglnaitaibvte/Build/Products/Debug/DiskHog.app/Contents"
dev=/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/Library
testtool=$(xcrun -f xctest)
for suite in GrowthAnalysisTests GrowthExportTests ProjectAttributionTests GrowthAlertTests CapacityForecastTests; do
  DYLD_INSERT_LIBRARIES="$app/MacOS/DiskHog.debug.dylib" DYLD_FRAMEWORK_PATH="$app/Frameworks:$dev/Frameworks" DYLD_LIBRARY_PATH="$app/MacOS:$dev/usr/lib" LLVM_PROFILE_FILE="$TMPDIR/DiskHog-unit-%p.profraw" "$testtool" -XCTest "DiskHogTests.$suite" "$app/PlugIns/DiskHogTests.xctest" || exit 1
done
```

## UI checks

The initial XCUITest launch and the separate `test-without-building` retry stalled before a case ran. No native UI test pass is claimed. The Debug app was exercised separately through macOS accessibility at minimum width with `--ui-testing --ui-testing-growth --ui-testing-growth-pin --ui-testing-minimum-width`. The first manual record was 1 GB and the second 3 GB. The visible ranking, detail and directory tree agreed on +2 GB. The ranking showed +200%. Switching to daily mode, returning to the pin and clearing it worked. Additional sample runs covered empty history, project watches, sorting, the seven-day baseline, directories and settings. These checks used isolated samples. They did not exercise a live home scan or real Full Disk Access.

## Excerpts and log SHA-256 values

```text
0af5e92f89772bd824d990576ccdfcf6f52d7dfdea754d4257175514d8bff669  finalbuild.log
** TEST BUILD SUCCEEDED **
14353a86e91ae753fe08ab72ffec8d9a557e6326e69c8c4a2c84e93778007385  CapacityForecastTests.log
Executed 6 tests, with 0 failures (0 unexpected) in 0.003 (0.005) seconds
fae9c497980c01161714553ad3723f9c4a2c57185876e2d60af3ac79c6aa4352  GrowthAlertTests.log
Executed 4 tests, with 0 failures (0 unexpected) in 0.082 (0.083) seconds
3ae33b67874c516204baf36319cd4ded1df7caad61ec5cc9b2da7a23fe5ecc6a  GrowthAnalysisTests.log
Executed 41 tests, with 0 failures (0 unexpected) in 0.384 (0.389) seconds
a4100589a8480c6833a2f6559a275cb5627f4aab331cb2a5dd6a9d411aee606f  GrowthExportTests.log
Executed 5 tests, with 0 failures (0 unexpected) in 0.013 (0.016) seconds
02619df8e93d754917ab0c8e3295040e752139e8e184bef94864866f823c7045  ProjectAttributionTests.log
Executed 4 tests, with 0 failures (0 unexpected) in 0.033 (0.038) seconds
394e11cc656578697d3ecc113d8d396be2cccf155d38fc651f290513c7379fac  pin.log
Delta 目录净变 +2 GB
Row 大小 3 GB，变化 +2 GB，增长率 +200%，~/Build
pressing growthRow.Build
Press growthRow.Build 0
check end
919a0ea9d58f9a508eae7df89860cd3d148bba60bd5c83c3db34178797f17ef1  standard.log
Directory, settings OK
2ed81bf7a5f67f63ae8639f43d033b5da2572966ad62a8ecc1997f96e3db05aa  projects.log
Projects and watches OK
1c91c1ecb243b2b9a27d6a34c16397dc4ea9c6fb0595e5fa53452aeb8d120d5c  empty.log
Empty history and capacity OK
```
