# DiskHog Quick Reference

## Open And Run

```bash
open DiskHog/DiskHog.xcodeproj
```

```bash
xcodebuild \
  -project DiskHog/DiskHog.xcodeproj \
  -scheme DiskHog \
  -configuration Debug \
  -destination 'platform=macOS'
```

## Test

```bash
xcodebuild test \
  -project DiskHog/DiskHog.xcodeproj \
  -scheme DiskHog \
  -destination 'platform=macOS'
```

UI tests use deterministic launch arguments from `DiskHogUITests.swift`:

- `--ui-testing`: bypasses live permission gating and opens a regular window.
- `--ui-testing-statistics`: starts directly in the statistics tab.

## Release Helpers

```bash
./DiskHog/scripts/verify-build-config.sh
./DiskHog/scripts/build-release.sh
./DiskHog/scripts/smoke-launch.sh
./DiskHog/scripts/create-dmg.sh
./DiskHog/scripts/build-and-package.sh --notarize --yes
./DiskHog/scripts/notarize-and-staple.sh ./DiskHog/DiskHog-1.0.dmg
./DiskHog/scripts/test-permission-detection.sh
```

Distribution builds require `DEVELOPER_ID_APPLICATION` and a `notarytool` keychain profile. See [Build Configuration](./BUILD_CONFIGURATION.md#release-process) and [Release Distribution Pipeline](./plans/2026-04-29-release-distribution-pipeline.md).
`build-and-package.sh --notarize` validates the Developer ID identity and notary profile before building. `verify-build-config.sh` validates effective Release build settings from Xcode and fails on required mismatches. `smoke-launch.sh` validates that a built app can launch outside XCTest.

## Core Paths

- App entry: `DiskHog/DiskHog/DiskHogApp.swift`
- Source root: `DiskHog/DiskHog`
- Unit tests: `DiskHog/DiskHogTests`
- UI tests: `DiskHog/DiskHogUITests`
- Docs root: `DiskHog/docs`
- Guides: `DiskHog/docs/guides`

## Documentation

- [Architecture Guide](./guides/architecture.md)
- [Onboarding Guide](./guides/onboarding.md)
- [Project Structure](./PROJECT_STRUCTURE.md)
- [Testing Guide](./TESTING_GUIDE.md)
- [Build Configuration](./BUILD_CONFIGURATION.md)
- [Release Distribution Pipeline](./plans/2026-04-29-release-distribution-pipeline.md)
- [Permission Detection](./PERMISSION_DETECTION.md)
- [Sandbox and Permissions](./SANDBOX_AND_PERMISSIONS.md)

## Runtime Facts

- Real scans target top-level files and directories in the current user's home directory.
- Full Disk Access materially improves scan coverage.
- Scans include hidden files and directories, including dot-directories.
- Interactive scans can be canceled while the loading state is visible.
- Partial scans show a warning and do not write historical snapshots.
- Background snapshots are checked hourly and are saved only when Full Disk Access is available and scan coverage is complete.
- Snapshots are written to `~/Library/Application Support/DiskHog/`.
- Snapshot retention is 90 days.
