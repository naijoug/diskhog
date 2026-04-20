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
./DiskHog/scripts/create-dmg.sh
./DiskHog/scripts/test-permission-detection.sh
```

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
- [Permission Detection](./PERMISSION_DETECTION.md)
- [Sandbox and Permissions](./SANDBOX_AND_PERMISSIONS.md)

## Runtime Facts

- Real scans target the current user's home directory.
- Full Disk Access materially improves scan coverage.
- Snapshots are written to `~/Library/Application Support/DiskHog/`.
- Snapshot retention is 90 days.
