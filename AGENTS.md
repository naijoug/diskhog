# AGENTS.md

This file governs the entire repository rooted at `/Users/guojian/Workspace/naijoug/diskhog`.

## Project Snapshot

- Project: `DiskHog`
- Platform: native macOS app
- Stack: Swift, SwiftUI, Charts, XCTest
- Entry point: `DiskHog/DiskHog/DiskHogApp.swift`
- Xcode project: `DiskHog/DiskHog.xcodeproj`
- Docs root: `DiskHog/docs`

The repo was reviewed against the current structure on April 20, 2026.

## Architecture Map

- `DiskHog/DiskHog/Models`: app data models such as `DiskItem`, `DiskSnapshot`, and chart points.
- `DiskHog/DiskHog/Services`: permission detection, disk scanning, persistence, chart shaping, logging, and scheduled snapshots.
- `DiskHog/DiskHog/ViewModels`: top-level state and screen-specific state for content, disk usage, and statistics.
- `DiskHog/DiskHog/Views`: SwiftUI presentation for onboarding, disk usage browsing, and statistics.
- `DiskHog/DiskHogTests`: unit tests for services and view models.
- `DiskHog/DiskHogUITests`: smoke-style UI tests using deterministic launch flags.
- `DiskHog/docs`: product, build, testing, and maintenance documentation.
- `DiskHog/scripts`: shell helpers for verification, release builds, packaging, and permission checks.

## Working Rules

- Keep documentation aligned with the actual repo layout. If commands, file paths, or architecture change, update `README.md` and the relevant files in `DiskHog/docs`.
- Keep `CLAUDE.md` as a symlink to `AGENTS.md` at the repository root.
- Prefer adding or updating tests when changing behavior in `Services` or `ViewModels`.
- Avoid editing `DiskHog/DiskHog.xcodeproj/project.pbxproj` manually unless the task explicitly requires project configuration changes.
- When describing the architecture, document the current reality:
  - `DiskHogApp` owns app bootstrap and `SnapshotScheduler`.
  - `ContentView` owns top-level gating and tab selection through `ContentViewModel`.
  - `DiskUsageListView` and `StatisticsView` currently create their own service-backed view models.
- Preserve Chinese copy already used in the product UI unless the task requests localization changes.

## Build And Test Commands

Run commands from the repository root unless a task says otherwise.

```bash
open DiskHog/DiskHog.xcodeproj

xcodebuild \
  -project DiskHog/DiskHog.xcodeproj \
  -scheme DiskHog \
  -configuration Debug \
  -destination 'platform=macOS'

xcodebuild test \
  -project DiskHog/DiskHog.xcodeproj \
  -scheme DiskHog \
  -destination 'platform=macOS'

./DiskHog/scripts/verify-build-config.sh
./DiskHog/scripts/build-release.sh
./DiskHog/scripts/create-dmg.sh
./DiskHog/scripts/test-permission-detection.sh
```

## Documentation To Keep In Sync

- `README.md`: root overview, commands, and top-level architecture summary.
- `DiskHog/docs/PROJECT_STRUCTURE.md`: canonical repo tree and navigation map.
- `DiskHog/docs/QUICK_REFERENCE.md`: short operational commands and doc pointers.
- `DiskHog/docs/guides/architecture.md`: current execution flow and component boundaries.
- `DiskHog/docs/guides/onboarding.md`: first-read order and contributor workflow.

## Verification Expectations

- For documentation-only changes, verify links, paths, and command targets.
- For code changes in the app, prefer at least the relevant `xcodebuild test` run when the environment allows it.
- If tests are skipped or fail for environmental reasons, state that explicitly.
