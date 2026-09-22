# Review Fixes — September 22, 2026

Status: source fix verified; public release acceptance remains incomplete.

## Scope and Environment

- Base commit: `b8ad2da`; validation includes the existing uncommitted functional fixes plus this scanner isolation fix. The exact source, tests, and project inputs are identified in [source-sha256.txt](./2026-09-22-review-fixes/source-sha256.txt).
- Host: macOS 26.5.2 (25F84), Apple Silicon; Xcode 26.6 (17F113).
- Configuration: Debug, arm64, Swift 5 language mode. This is not a whole-project Swift 6 migration check.
- The scan service retains synchronous helpers on the main actor and passes only a `@Sendable` factory into detached scans. Each scan creates and uses a separate `FileManager` inside its task. No unchecked sendability or unsafe isolation exemption is used to silence the warning.
- The injected disappearing-file fixture remains covered. A new regression checks that recursive filesystem access and file-manager construction occur off the main thread.

## Executed Verification

```bash
xcodebuild test \
  -project DiskHog/DiskHog.xcodeproj \
  -scheme DiskHog \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath /tmp/diskhog-progress-review \
  -resultBundlePath /tmp/diskhog-review-fixes.xcresult \
  -only-testing:DiskHogTests \
  -parallel-testing-enabled NO \
  > /tmp/diskhog-review-fixes.log 2>&1
```

Run outside the tool sandbox because the preceding progress review established that the sandbox prevents SwiftUI preview-macro execution. The test host uses in-memory bootstrap storage and disables the scheduler; disk fixtures use temporary directories.

- Exit status: **0**; **106 tests, 0 failures**. All seven unit-test classes ran, including scan, view-model, storage, scheduler, permission, and chart cases.
- The `FileManager` concurrency warnings observed before this fix are absent. No app-source compilation warnings were emitted in this run.
- Remaining build diagnostics: AppIntents metadata extraction was skipped because there is no AppIntents dependency; the installed XCTest libraries target macOS 14 while the test target declares macOS 13. These are retained in the evidence, not counted as clean-build results on macOS 13.
- Concise test results, build diagnostics, and the full-log SHA-256 are preserved in [unit-tests.txt](./2026-09-22-review-fixes/unit-tests.txt). The raw log and `.xcresult` remain temporary conveniences; the excerpts and source manifest are the durable record.

## Existing Candidate and Remaining Acceptance

The preceding September 22 progress review checked the existing `DiskHog/DiskHog-1.0.dmg`: its signature passed `codesign --verify`, its SHA-256 matched `8f8ad9a9026097aca1745b319bb0607293317edf7c10a4d2ffe45024ddc3bf74`, and `stapler validate` reported that no ticket was attached. These checks apply to the September 20 candidate, which **does not include this scanner fix**.

Before public distribution:

1. Build a new signed candidate from the fixed source, then notarize, staple, and verify Gatekeeper acceptance using the [release process](../BUILD_CONFIGURATION.md#release-process).
2. Complete the signed app's real permission transition, home-directory scan, and snapshot persistence. The previous acceptance attempt stopped at the permission gate; this unit-test run does not resolve it.
3. Complete clean-account installation, older macOS and physical Intel checks, accessibility, and large-home/long-running performance acceptance in the [distribution checklist](../DISTRIBUTION_CHECKLIST.md).

UI tests, x86_64 tests, release packaging, and real-home acceptance were not rerun for this source fix. Earlier results remain historical. No public release is certified by this report.
