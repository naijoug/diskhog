# Daily recording and growth analysis validation

Date: October 26, 2026 (America/Los_Angeles). Environment: Apple Silicon macOS 26.5.2, Xcode 26.6 / build 17F113. This is a local development implementation, not a signed/public release.

## Implemented and checked

- App-lifetime automatic recording with login-item settings, activity/date checks, cancellation and one in-flight capture.
- Immutable daily automatic baseline plus a separately retained latest manual capture.
- Additive JSON schema compatible with old records, 90-day retention and truthful cleanup errors.
- Application bundle/data attribution and stable directory comparisons, including newly appearing and removed entries, missing dates and incompatible scopes.
- Resizable analysis window with overview, daily trend, application/detail and directory views, recording settings and menu summary.

### Automated checks

1. The complete unit-test target passed **120 tests** on the first integrated implementation. This includes existing scan, storage, permission, bootstrap, view-model, chart and update regressions. See [full unit excerpt](2026-10-26-daily-recording/diskhog-daily-tests.txt).
2. After scheduler history-cache/retention changes, the affected storage, bootstrap and growth classes passed **48 tests**. See [focused regression excerpt](2026-10-26-daily-recording/diskhog-daily-final-tests.txt).
3. Final `GrowthAnalysisTests` passed **15 tests, zero failures**, including real temporary filesystem scanning, JSON persistence and cross-day application/cache growth without opening a view. See [final growth excerpt](2026-10-26-daily-recording/diskhog-growth-verified.txt).
4. The final Debug app builds successfully with local ad-hoc signing. See [build excerpt](2026-10-26-daily-recording/diskhog-growth-layout-build.txt). Project plist validation and `git diff --check` passed; `CLAUDE.md` remains a symlink to `AGENTS.md`.

Commands used the project/scheme in the [Testing Guide](../TESTING_GUIDE.md), macOS destination, derived data `/private/tmp/diskhog-daily-build`, and the already available Sparkle package cache `/private/tmp/rememberme-updater-packages` with automatic package resolution disabled. Final local builds set `CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=`. No personal/company signing identity or remote account was used.

The real-files integration test initially exposed inconsistent `/private/var` versus `/var` comparisons in application-data parent paths. Root, parent and persisted location normalization fixed it; the final test verifies that a 200-byte cache increase produces a 200-byte application and directory increase. Earlier failing runs are not counted as passes.

### Native UI inspection

The app was launched with `--ui-testing --ui-testing-growth`, which uses in-memory sample data, disables scan/login controls, and starts no background scheduler. Native computer-use screenshots and accessibility inspection verified:

- Overview cards and daily chart are visible, with the sample application showing 5 GB and +1 GB.
- The ranking opens the application detail sheet with its trend, attribution reason and directory path; Done returns to the overview.
- The directory tab shows the corresponding directory and its growth.
- Settings shows automatic-recording and login controls with scope/retention explanation.
- Toggling automatic recording off changes the footer to the paused state without touching standard defaults.

Visual inspection led to containing accessibility identifiers instead of propagating them to child controls, hiding redundant picker labels, and using an expanded y-scale and calendar-day labels for the total trend. Samples are explicitly labeled in the footer. This inspection does not establish real file coverage or login registration.

### Blocked and unexecuted checks

- Three new `testGrowth...` XCTest UI cases compile, but the UI runner was killed before establishing its connection, both without signing and with local ad-hoc signing. **These UI tests did not execute and are not passing checks.** See [runner failure excerpt](2026-10-26-daily-recording/diskhog-growth-ui.txt). Native interaction checks above provide separate evidence.
- No production Full Disk Access grant, actual home/shared-Library capture, overnight wake/login run, or signed installed-app registration was performed. These require manual acceptance with the installed application. No login item or system permission was changed.
- Current capture scope is the home directory, `/Applications`, and `/Library`, with logical file sizes and five levels of directory summaries. This is not full-volume coverage, allocated-space accounting, or external-disk support. Unknown/shared attribution remains available in directory analysis.
- Xcode emits test-framework deployment-target warnings (test frameworks built for macOS 14 versus target macOS 13). The current machine passes unit checks; macOS 13 runtime compatibility was not tested.

## Documentation reconciliation

The following implementation changes made the previous runtime descriptions stale; affected documentation was updated rather than treating those old statements as requirements:

| Previous documentation | Corresponding code | Difference and handling |
|---|---|---|
| Architecture background flow / Quick Reference: hourly, no immediate bootstrap capture | `DiskHogApp.swift`, `SnapshotScheduler.swift` | Production now checks immediately and on activity, with a minute date check; descriptions updated. |
| README / AGENTS / Onboarding: home-only scanning | `UsageAnalysisService.swift` | Home plus `/Applications` and `/Library`; exact scope and remaining exclusions documented. |
| Architecture / AGENTS: production tabs owned by ContentViewModel, old list/statistics screens | `ContentView.swift`, `GrowthDashboardView.swift` | New workspace owns production tabs and uses a shared recorder; legacy role explicitly identified. |
| Architecture model notes: top-20-only history | `DiskSnapshot.swift`, `UsageAnalysis.swift`, `StorageService.swift` | Optional full aggregate metadata and separate manual results added; legacy JSON compatibility described. |

No claim is made that unchecked documentation is consistent. Existing unrelated update/release work in the checkout was preserved.

Source hashes and concise verification excerpts are saved in [the evidence directory](2026-10-26-daily-recording/source-sha256.txt). Full logs and xcresult bundles remain in `/private/tmp`; the excerpts and hashes preserve the relevant outcomes.
