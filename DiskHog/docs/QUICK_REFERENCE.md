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

Signed candidate and optional GitHub draft (external private signing config + local Keychain):

```bash
./DiskHog/scripts/release.sh
./DiskHog/scripts/release.sh --draft
```

See [Automatic Updates](./AUTO_UPDATES.md) for key storage, increasing build numbers, and upgrade checks.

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

- Production records the home directory and `/Applications`; system `/Library` is opt-in, and the UI displays the actual saved scope.
- Full Disk Access materially improves scan coverage.
- Scans include hidden files and directories, including dot-directories.
- Interactive scans can be canceled while the loading state is visible.
- Partial scans show a warning and do not write historical snapshots.
- Background recording checks at launch/activity and on date changes; it writes only a complete daily baseline with Full Disk Access. Manual results are separate. Enable login startup in Settings for unattended use.
- Snapshots are written to `~/Library/Application Support/DiskHog/`.
- Snapshot retention is 90 days.

See [Daily Recording and Growth Analysis](DAILY_RECORDING.md) for automatic recording, attribution and compatibility.
