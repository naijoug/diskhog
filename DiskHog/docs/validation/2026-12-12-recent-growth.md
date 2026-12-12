# Recent growth verification · 2026-12-12

Source `56a134b6078fdea64d55e4bbd9e19ab9c05e99d8`, arm64 macOS 27.2.1, Xcode 27.2 (27B52), Sparkle 2.10.0. The Debug app and test bundles compiled. Diagnostics included skipped App Intents metadata and test binaries targeting macOS 13 linked against Xcode test libraries built for macOS 14.

## Verification

From the repository root, the following unit test run passed all 95 cases. Regression cases cover the spike threshold and boundaries, peak dates, window changes, gaps, missing index data and history restored from disk.

```bash
xcodebuild -project DiskHog/DiskHog.xcodeproj -scheme DiskHog -destination 'platform=macOS,arch=arm64' -parallel-testing-enabled NO -disableAutomaticPackageResolution test \
  -only-testing:DiskHogTests/GrowthAnalysisTests \
  -only-testing:DiskHogTests/StorageServiceTests \
  -only-testing:DiskHogTests/GrowthExportTests \
  -only-testing:DiskHogTests/GrowthAlertTests \
  -only-testing:DiskHogTests/ProjectAttributionTests \
  -only-testing:DiskHogTests/CapacityForecastTests
```

The following native UI run and retry both timed out enabling macOS automation before any case ran.

```bash
xcodebuild -project DiskHog/DiskHog.xcodeproj -scheme DiskHog -destination 'platform=macOS,arch=arm64' -parallel-testing-enabled NO -disableAutomaticPackageResolution test-without-building \
  -only-testing:DiskHogUITests/DiskHogUITests/testRecentSpikeFilterFindsEarlierJumpWithFlatLatestComparison \
  -only-testing:DiskHogUITests/DiskHogUITests/testGrowthRateSortAndDailyChangeUseSelectedBaseline \
  -only-testing:DiskHogUITests/DiskHogUITests/testProjectHistoryForecastAndGrowthWatch \
  -only-testing:DiskHogUITests/DiskHogUITests/testPinnedScanComparesManualResultsAndRestoresDailyMode
```

Separate macOS accessibility checks used the Debug app at minimum width with `--ui-testing --ui-testing-growth --ui-testing-minimum-width`. With `--ui-testing-growth-projects`, selecting the previous record and the lightning bolt showed only Build. The latest interval was flat. The detail identified the earlier 3 GB jump and showed steady growth for Xcode. The standard fixture displayed the insufficient-history explanation. Sorting, the seven-day baseline, project watches and the `--ui-testing-growth-pin` before/after comparison also passed. These checks used isolated samples. They do not establish real filesystem coverage.

## Log hashes and excerpts

```text
548bfb4f592afa5b168545509c3e19d3a09258b6b5e1c234ba302b609df55a5f  debug.log
6571398c3ebfbaa1cc13a641e6fe1d891720fbffcd9a2be3ace4369197294c76  unit.log
98515b21e0d8eeb978948f9cadfeecf930ef74b1cd8485a590dd2e06ff53bf26  spike.log
821bc18c8ba3e13e1d4e0f542b1c78d12006115b2c8fef6cd7747b88bbe9b6d2  limited.log
3cbf3dcf6d21f96f71d39a4f74da050d6b2d47a07ac694712cc6bdc0d0b03869  ui.log
cae8eae03ed44ca9639e5e9a4a18c22388d8bec27a7be437d00fb8b6b79d6248  ui2.log
919a0ea9d58f9a508eae7df89860cd3d148bba60bd5c83c3db34178797f17ef1  standard.log
394e11cc656578697d3ecc113d8d396be2cccf155d38fc651f290513c7379fac  pinned.log
2ed81bf7a5f67f63ae8639f43d033b5da2572966ad62a8ecc1997f96e3db05aa  projects.log
Executed 95 tests, with 0 failures (0 unexpected) in 2.681 (2.724) seconds
大小 4 GB，变化 无变化，增长率 0%，近期突增，~/Build
近期突增 最大增量 12/10 → 12/11  +3 GB
Steady growth OK
Insufficient records OK
```
