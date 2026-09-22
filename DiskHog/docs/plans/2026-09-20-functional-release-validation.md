# Functional Release Validation, September 20, 2026

Status: local release candidate rebuilt; public release is not approved.

Environment: macOS 26.5.2 (25F84), Apple Silicon. Base commit: `b8ad2da`.
Results below cover the working-tree changes from this review, not just the base commit.

September 22 follow-up: the cited temporary evidence is historical; the progress review found the final unit, packaging, and real-home acceptance logs no longer present in `/tmp`. The DMG checksum still matched this record. New test results and source hashes are preserved in the [September 22 review-fix report](../validation/2026-09-22-review-fixes.md); the source fixes there are not included in this DMG. Historical passes below do not certify the newer source or close the remaining acceptance gaps.

## Fixes Verified

- Deep directory enumeration now records access failures below the display-depth boundary, so partial scans cannot masquerade as complete snapshots.
- Scan cache entries respect display depth, do not retain partial results, and cannot bypass task cancellation.
- Broken symbolic links are counted as links instead of causing a root-item scan failure.
- Initial scan, refresh, and drill-down share one cancellable task. Duplicate requests are rejected and canceled results are not published or saved.
- Refresh propagates new children and totals to ancestors and the root list, preserving updates after back navigation.
- Top-level directories such as Documents and Downloads produce the correct chart categories. Zero-size categories do not produce pie sectors.
- UI/XCTest startup uses in-memory storage without a scheduler. UI tests no longer terminate System Settings.
- Nested fixed-height views no longer clip the app header. Directory rows are native buttons, pie colors match their legend, and line charts include points for single-day history.
- The scheduler cancels in-flight scans on stop, coalesces requests, tolerates stop/restart, and rechecks permission and existing daily history before writing. Future-dated history no longer suppresses today's snapshot.
- New snapshots omit nested children while old JSON remains readable. Save failures and retention failures have separate user-visible warnings.
- Retention uses the original file URL after time-zone changes; an invalid storage-directory path or wholly unreadable history now reports an error.
- DMG packaging uses a unique mount path, handles spaces and same-name volumes, and unmounts its own image when interrupted by an error.
- Permission onboarding now explains adding the current build with `+`, offers a current-bundle Finder reveal action, and keeps the controls visible in a scrollable layout. The initial permission gate is closed before any permission check completes.
- A file disappearing between enumeration and metadata retrieval now marks just that item as skipped, preserving accessible siblings and keeping the report partial.

## Executed Checks

| Check | Current evidence |
| --- | --- |
| Unit target, arm64 | 105 tests, 0 failures in the final full run; `/tmp/diskhog-final-filesystem-validation.log` |
| Unit target, x86_64 | Earlier full run: 103 tests, 0 failures under Rosetta. After the final scan and permission-gate changes, all 29 affected tests passed; `/tmp/diskhog-rosetta-unit.log`, `/tmp/diskhog-final-rosetta-regression.log` |
| UI target | 12 unique cases exercised across scoped runs. The original 11-case run exposed 4 directory accessibility failures, all subsequently corrected and passed; a new native menu-bar test also passed. `/tmp/diskhog-ui-audit.log`, `/tmp/diskhog-final-regression.log`, `/tmp/diskhog-native-menu.log` |
| Initial permission gate | 12 view-model tests and both affected window/menu-bar UI cases passed. The two opt-in acceptance cases correctly skipped with no opt-in configuration; skips are not counted as acceptance passes. `/tmp/diskhog-permission-gate-regression.log` |
| Signed-app denied-state acceptance | The final signed candidate launched through the configured XCTest target, its running bundle path matched the candidate path, and all three permission controls were hittable and within the visible scroll area. Passed: `/tmp/diskhog-final-denied-acceptance.log`. An onboarding screenshot was inspected from `/tmp/diskhog-permission-evidence/` |
| Signed-app real-home acceptance | The explicit real-home case failed at the actual permission gate, before a complete scan or snapshot could be verified; `/tmp/diskhog-current-candidate-acceptance.log`. Permission reconfiguration was requested from the user and has not been authorized or performed |
| Real filesystem integration | Actual temporary files, a deep unreadable hidden directory, and a broken link. Partial scan saved nothing; after permissions were restored, scan totals, JSON reload, and statistics matched. Included in the final unit runs |
| Bounded scan fixture | 5,000 files in 20 hidden directories: 640,000 bytes counted correctly at both display depths. arm64 took 0.046s at depth 0 and 0.271s at depth 5; Rosetta took 0.025s and 0.307s. Fixture creation is excluded; these are individual warm-host runs, not representative home-scan benchmarks |
| Snapshot size/compatibility | A directory containing 10,000 in-memory file records produced a 399-byte summary JSON. Legacy nested JSON still loaded with original IDs and totals |
| Scheduler races | Controlled continuations verified stop, restart, coalescing, permission revocation, and foreground-write precedence. Cross-time-zone retention regression failed before its fix and passed afterward |
| Visual inspection | Actual disk list and chart screenshots inspected. Header is visible; Documents and Downloads colors and percentages agree. Chart attachment exported to `/tmp/diskhog-chart-evidence/` |
| Packaging | Final `build-and-package.sh --yes` passed using Developer ID signing; `/tmp/diskhog-release-final-candidate.log`. The packaging fix was separately verified with a spaced `TMPDIR` while another DiskHog volume stayed mounted; `/tmp/diskhog-packaging-spaces.log` |
| Packaging failure cleanup | In a separate temporary project, a wrapper returned exit 42 immediately after a successful real mount. The packaging trap detached that image and removed its mount directory, leaving the independent read-only QA volume intact; `/tmp/diskhog-packaging-failure.log` |
| Startup smoke | Release process stayed alive for the 5-second isolated smoke test |
| Menu-bar entry | Native menu-bar scene opened through its status item, navigated into Documents, and returned successfully in sample-data mode. The signed-app acceptance case separately opened the final candidate's real permission gate |
| Normal startup | The signed candidate's startup and denied-permission UI are verified. The authorized transition and real-home scan remain blocked; this is not clean-account acceptance |
| Existing host FDA setting | System Settings showed `DiskHog.app` with Full Disk Access on, but its Show in Finder action did not reveal an identifiable app folder and the current signed candidate still failed the real permission probe during acceptance. No permission settings were changed |
| App and DMG signatures | `codesign --verify` passed outside the tool sandbox |
| Release entitlements | No `get-task-allow`; Hardened Runtime exception values remain false |
| Architectures | Release image contains `x86_64 arm64`; tests ran natively on arm64 and under Rosetta for x86_64 |
| Disk image contents/checksum | The packaging-regression image was mounted and its contents and embedded signature checked; all QA mounts were removed. The final rebuilt image passed `hdiutil verify` and signature validation |
| Gatekeeper | Rejected with `source=Unnotarized Developer ID`, as expected without notarization |
| Notary profile | `notarytool history --keychain-profile DiskHogNotary` reported no keychain item |
| Repository checks | `git diff --check` passed; `CLAUDE.md` remains a symlink to `AGENTS.md` |

The sandbox initially prevented SwiftUI macro execution and produced misleading code-signing verification errors. The relevant commands were rerun outside the sandbox. Those initial errors are not counted as passing checks. Xcode emitted an AppIntents metadata warning for the Release build and test-framework deployment-target warnings during test compilation; there were no app source compilation warnings.

## Candidate Artifact

- Path: `DiskHog/DiskHog-1.0.dmg`
- Signing identity: `Developer ID Application: <Developer ID Team> (<TEAM_ID>)`
- SHA-256: `8f8ad9a9026097aca1745b319bb0607293317edf7c10a4d2ffe45024ddc3bf74`
- This candidate is signed but not notarized or approved for public distribution.

## Remaining Release Evidence

1. Configure the notary profile locally, then follow the [release process](../BUILD_CONFIGURATION.md#release-process) to submit, staple, and obtain Gatekeeper acceptance.
2. Confirm permission reconfiguration for the current candidate, then verify the authorized scan and snapshot flow. The [clean-account procedures](../DISTRIBUTION_CHECKLIST.md#clean-account-verification) remain required separately, including the installed-app grant and first-run flow.
3. Verify the declared older macOS and physical Intel runtime support, keyboard/VoiceOver behavior, and large-home/long-running performance. Rosetta tests, bounded fixtures, and sample-data UI tests do not establish these results.

The goal remains incomplete and is blocked on user authorization, notary credentials, and the remaining acceptance environment. The missing notary profile has been confirmed across three consecutive resumed goal turns; local code and packaging work completed in those turns does not satisfy that external release gate. No release was published and the distribution checklist has not been signed off.
