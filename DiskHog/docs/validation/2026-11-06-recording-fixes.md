# Recording fixes and local installation — November 6, 2026

## Changes

- Production history loading and save/retention execute off the main actor. Save and retention reuse one decoded history set. A recursive lock serializes synchronous legacy access with asynchronous production operations. Scheduler publication ignores superseded refreshes and stopped tasks.
- Recursive scans and the deep size enumerator prune descendants whose filesystem device differs from the requested root. Intentional mount exclusions do not count as incomplete coverage. Metadata failures within scope still prevent a baseline.
- Capture metrics now use `allocated-bytes-v3-depth5-same-device` (or the logical equivalent in fixtures), preventing misleading growth comparisons with previous captures that could include nested mounts. Existing JSON stays readable.
- The installed local build is version 1.1.1, build 3, built from this working tree. It is not a published GitHub/Sparkle release.

## Executed verification

- Full `DiskHogTests` target passed **135 tests, zero failures**. New regressions cover background I/O, one history load per save, concurrent manual/automatic persistence, cancellation before writing, filesystem boundaries at depths 0/1/5 in both size modes, and comparison isolation across the metric change. Existing injected-clock and real-temporary-files next-day recording tests also passed.
- Release build succeeded for the generic macOS destination, with coverage disabled. The app and embedded Sparkle code were signed using the same Developer ID identity as the existing installation, `N7VU72TZB8`. Deep strict code-signature verification passed before and after installation. This build was not submitted for new notarization.
- Installed at `/Applications/DiskHog.app`. The old application is retained at `/private/tmp/DiskHog-before-1106.app` for rollback.
- The user completed the macOS privacy-settings authentication. The previous development-build Full Disk Access entry was removed and the installed app re-added through System Settings after simply adding it again retained an ineffective grant. The production permission screen cleared and automatic scanning began.
- Enabled **登录时启动 DiskHog** through the installed app's Settings. The UI toggle is on. `sfltool dumpbtm` independently reports `enabled, allowed, notified`, `com.diskhog.DiskHog`, and `file:///Applications/DiskHog.app/`. **每天使用电脑时记录一次** is on.
- A real automatic baseline was saved at **07:48:59 PST**, following a scan started at 07:42:52. It contains 91,031 analysis entries, uses `allocated-bytes-v3-depth5-same-device`, and covers the current home and `/Applications`. The UI showed **今日已记录**. All five pre-existing JSON files retained their SHA-256 hashes.
- Closing the analysis window left the process running. At 07:50 the app was terminated and relaunched through LaunchServices without `--open-analysis` or UI-test arguments. Without opening the menu, logs confirmed scheduler startup, six loaded records, real Full Disk Access and **今日快照已存在，跳过创建**. Today's baseline hash remained unchanged. The minute timer also ran at 07:51:29 and skipped the existing baseline without opening any window or menu.
- The final compatibility fixture was strengthened to distinguish v2 allocated records from v3 allocated records and accept a prior v3 baseline. All **21 GrowthAnalysisTests passed** after that test-only change. Production source and installed binary were unchanged.
- Actual logout/login and overnight wake have not been performed. Next-day scheduling was verified with the injected-clock integration tests, while today's recording and ordinary relaunch were verified in the installed app.

## Commands and evidence

The unit run used `xcodebuild test -project DiskHog/DiskHog.xcodeproj -scheme DiskHog -destination 'platform=macOS' -only-testing:DiskHogTests -parallel-testing-enabled NO`, with derived data `/private/tmp/diskhog-fixes-1106`, the pinned Sparkle cache `/private/tmp/rememberme-updater-packages`, disabled automatic package resolution and ad-hoc test signing. The final xcresult is `/private/tmp/diskhog-fixes-1106/Logs/Test/Test-DiskHog-2026.11.06_00-48-02--0800.xcresult`.

Release used `/private/tmp/diskhog-fixes-1106-release`, `CODE_SIGNING_ALLOWED=NO`, `ENABLE_CODE_COVERAGE=NO`, `CLANG_COVERAGE_MAPPING=NO`, and `CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO`, followed by `scripts/sign-sparkle.sh`. Live inspection used the documented `--open-analysis` entry point with real production storage, no UI-test flags and no permission bypass. The initial menu-only computer-control calls timed out; opening the real analysis window allowed normal UI inspection.

Test excerpts, runtime metadata and source hashes are in [the evidence directory](2026-11-06-recording-fixes/). The installed executable hash matches the signed Release build exactly. Existing test-framework deployment-target warnings remain. The new Sendable callback warning from an intermediate build was corrected before the final passing run.

## Documentation reconciliation

- `DAILY_RECORDING.md`, Scope and measurement, and `GrowthDashboardView.swift` said external volumes were excluded. `DiskScanService.swift` previously descended into nested mounts. This task makes both scan paths enforce the stated boundary and documents the exact root-device rule.
- `DAILY_RECORDING.md` identified the previous `allocated-bytes-v2-depth5` metric. `UsageAnalysisService.swift` now emits the v3 same-device metric. The guide was updated to explain compatibility and the new comparison baseline.
- `guides/architecture.md` now describes the background storage API, serialization and filesystem boundary. `TESTING_GUIDE.md` now identifies the added regression coverage.
