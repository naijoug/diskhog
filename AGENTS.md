# AGENTS.md

This file applies to the repository containing it and all subdirectories. Paths and commands below are relative to the repository root.

## Project Snapshot

- Project: `DiskHog`
- Platform: native macOS app
- Stack: Swift, SwiftUI, Charts, XCTest
- Entry point: `DiskHog/DiskHog/DiskHogApp.swift`
- Xcode project: `DiskHog/DiskHog.xcodeproj`
- Docs root: `DiskHog/docs`

## Runtime Boundaries

- `DiskHogApp` owns `AppBootstrap`, which creates shared `AppDependencies`, owns the `SnapshotScheduler`, and handles initialization failures.
- `ContentView` owns permission gating through `ContentViewModel`. Production tab selection lives in `GrowthWorkspace`; the legacy screen tabs remain in `ContentViewModel` for previews and regression tests.
- Production menu and analysis windows share one `SnapshotScheduler` through `AppDependencies`. `DiskUsageListView` and `StatisticsView` retain their legacy view models for previews/tests; persistence is exposed through `SnapshotStoring`.
- Production captures the current user's home directory (including hidden items and personal Library) and `/Applications`; system `/Library` and the current user’s Darwin cache and temporary directories are separate opt-in settings. The UI must state this scope rather than claim full-disk coverage. Partial or canceled scans must not produce historical snapshots; manual results must not overwrite daily automatic baselines.
- Production uses allocated file blocks for usage; old logical-size records remain readable and must not be compared as growth across measurement changes. Preserve compatibility with existing snapshot JSON, or provide migration behavior when changing its format. History retention is currently 90 days.
- The app uses direct distribution with Full Disk Access; UI-test sample data does not validate real permissions or filesystem coverage.

## Working Rules

- Complete the requested change and its relevant verification. Resolve routine implementation choices within the requested scope without requiring an intermediate review.
- Read documentation relevant to the task using the table below. Historical specs and plans provide context; they do not authorize additional work or impose unrelated task constraints.
- Update only documentation affected by changed commands, paths, behavior, or architecture. Update `README.md` when its overview or quick-start instructions change.
- Keep `CLAUDE.md` as a symlink to `AGENTS.md` at the repository root.
- Prefer adding or updating tests when changing behavior in `Services` or `ViewModels`.
- Make minimal `DiskHog/DiskHog.xcodeproj/project.pbxproj` changes when the requested work requires source registration or build configuration changes. Verify affected targets and avoid unrelated reordering.
- Preserve Chinese copy already used in the product UI unless the task requests localization changes.

## Read For The Task

| Task | Reference |
|---|---|
| Locate files or run build commands | [Project structure](DiskHog/docs/PROJECT_STRUCTURE.md), [Quick reference](DiskHog/docs/QUICK_REFERENCE.md) |
| Change ownership, scanning, or snapshot flow | [Architecture](DiskHog/docs/guides/architecture.md) |
| Change permission behavior | [Permission detection](DiskHog/docs/PERMISSION_DETECTION.md), [Distribution model](DiskHog/docs/SANDBOX_AND_PERMISSIONS.md) |
| Select tests or diagnose test setup | [Testing guide](DiskHog/docs/TESTING_GUIDE.md) |
| Prepare packaging or distribution | [Build and packaging](DiskHog/docs/BUILD_README.md), [Release process](DiskHog/docs/BUILD_CONFIGURATION.md#release-process) |
| Set up a checkout or maintain docs | [Onboarding](DiskHog/docs/guides/onboarding.md), [Documentation status](DiskHog/docs/guides/README.md#documentation-status) |

## Verification Expectations

- For documentation-only changes, verify links, paths, and command targets.
- For app changes, run affected XCTest classes or targets when the environment allows it; see the testing guide for commands and when UI, startup, or release checks apply.
- Fix failures caused by the requested change and rerun affected checks. Once they pass, broaden or repeat verification only for new changes, failures, or unresolved impacts.
- Finish by reporting the change, verification results, and any remaining limitations. Do not present skipped, environment-blocked, or historical checks as passing.

## Documentation and code discrepancies

- When repository documentation conflicts with the existing code, follow the conventions in the code. Explicit changes requested by the user take precedence.
- In the final response, report every documentation/code discrepancy found during the task individually, including the documentation location, corresponding code location, specific difference, and how it was handled. Report only verified differences; do not claim unchecked areas are consistent.

## External account operations

- Before external account operations, read and follow `/Users/guojian/Workspace/naijoug/AGENTS.md`. Preserve and follow this reference in worktrees and temporary checkouts created from this project.
