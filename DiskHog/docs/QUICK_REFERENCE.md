# DiskHog Quick Reference

Run commands from the repository root. Choose verification by change scope in the [Testing Guide](./TESTING_GUIDE.md#development-verification).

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

Run the unit-test target:

```bash
xcodebuild test \
  -project DiskHog/DiskHog.xcodeproj \
  -scheme DiskHog \
  -destination 'platform=macOS' \
  -only-testing:DiskHogTests
```

For a focused change, append a class to the selector, such as `-only-testing:DiskHogTests/DiskScanServiceTests`. Omitting `-only-testing` runs both unit and UI tests. See [Test Commands](./TESTING_GUIDE.md#test-commands) and [Test Isolation](./TESTING_GUIDE.md#test-isolation) for UI launch flags and current limits.

## Release Helpers

```bash
./DiskHog/scripts/verify-build-config.sh
./DiskHog/scripts/build-release.sh
./DiskHog/scripts/smoke-launch.sh
./DiskHog/scripts/create-dmg.sh
./DiskHog/scripts/build-and-package.sh --yes
```

These are individual helpers and an all-in-one local packaging command; running the all-in-one command includes verification, build, smoke, and DMG creation. For signing, notarization, and credentials, follow the canonical [Release Process](./BUILD_CONFIGURATION.md#release-process).

## Permission Diagnostics

```bash
./DiskHog/scripts/test-permission-detection.sh
```

This checks the host process's access, not the installed app's Full Disk Access grant. Follow [Permission Detection](./PERMISSION_DETECTION.md) for real app verification.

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
- [Build and Packaging](./BUILD_README.md)
- [Documentation Status](./guides/README.md#documentation-status)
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
