# Daily recording and growth analysis

Implemented in the October 26, 2026 working-tree change. This describes the implementation, not a signed-release or real-permission certification.

## User experience

The menu bar and analysis window share one live capacity reading for the home volume. Opening, revealing or focusing either surface requests a fresh reading, even when today already has a baseline or automatic recording is paused. Visible surfaces also refresh on wake and about every 30 seconds. These reads do not enumerate directories or write history. Both surfaces show the measurement time and retain the last successful reading with a warning if a refresh fails. **打开空间分析** opens a resizable window with **空间变化**, **目录浏览**, and **设置**. The overview shows volume totals, a daily trend, and application/directory rankings for growth, current size, and released space. Selecting an entry opens its history and associated paths with Finder navigation.

Automatic recording is enabled for the running app by default. The user must enable **登录时启动 DiskHog** in Settings to start the menu bar process on subsequent logins. This uses `SMAppService.mainApp`; system approval/status is shown rather than assumed. Closing the analysis window does not terminate the process. **退出 DiskHog** stops recording until the app is launched again; this is not a separate always-running helper.

## Scheduling and persistence

- The App initializer eagerly constructs `AppBootstrap` before passing it to `StateObject`; this avoids MenuBarExtra laziness delaying the shared `SnapshotScheduler` until the menu opens. Bootstrap starts recording independently of view presentation.
- Production listens for workspace wake, screen wake, session activity, app activation, and calendar day rollover (`NSCalendarDayChanged`). A one-minute `.common`-mode date check covers an awake session that crosses midnight; it does not scan once per minute. Active scans hold a `userInitiatedAllowingIdleSystemSleep` activity token so App Nap does not throttle background filesystem I/O while still permitting idle system sleep, and automatic/sudden app termination is disabled in `Info.plist`.
- At most one task is in flight. Automatic scans require enabled recording, Full Disk Access, and no automatic baseline for the current local calendar date. Manual requests share the same task owner.
- Entering system sleep (`willSleep`) or leaving the user session (`sessionDidResignActive`) cancels an active scan; display-only sleep (`screensDidSleep`) does not cancel or block daily recording while the Mac remains awake. Failure backs off automatic activity-triggered retries for 15 minutes within the same calendar day, and resets on day rollover. Explicit manual requests can retry immediately.
- Cancellation, lost permission, a date boundary crossed during scanning, or incomplete coverage prevents a history write.
- `snapshot_yyyy-MM-dd.json` holds the first complete automatic baseline for the day. Later automatic/legacy writes cannot overwrite it. `latest_manual.json` holds only the newest manual record and does not satisfy the automatic daily requirement.
- Production history loading, JSON encoding, writes and retention run off the main actor. Background scheduling retains lightweight snapshot summaries in memory while `SpaceInsightsCoordinator` hydrates `current`, `baseline`, and shallow historical series on demand when the analysis window is open and releases its report cache when closed. Standard directory entries omit redundant location/name fields in new JSON while older verbose JSON remains directly readable.
- Successful writes trigger 90-day retention. A retention failure is reported as a cleanup warning, not as a failed scan.
- No snapshots are invented for days without use. Comparisons label both actual timestamps and use the previous comparable automatic day, not necessarily yesterday. There is no fixed-noon mode in this version.

## Scope and measurement

Default scan roots are the current home directory (including hidden items and personal Library) and `/Applications`. Settings exposes **包括系统共享数据（/Library）** as an opt-in. This avoids root-protected system services preventing a complete personal-data baseline. During traversal, directories/files owned by another UID whose POSIX mode bits or ACLs (`EACCES`) deny access to the current user (e.g., `0700 root`/daemon folders), kernel DataVault/SIP paths (`lstat` returning `EPERM`, or `EPERM` on directory/file access when live Full Disk Access is already active), and ephemeral files that vanish (`ENOENT`) mid-scan beneath a root are ignored rather than counted as missing coverage, while unreadable current-user paths or TCC-protected paths without Full Disk Access still make the capture incomplete. Scope changes apply to a subsequent manual capture and the next daily baseline; the existing daily baseline stays immutable. This is explicitly shown in the UI. Other users, protected system areas, and external volumes are not included. Both recursive scanning and the deep size enumerator compare filesystem device IDs to the scan root and prune nested mounts before reading their contents. Excluded mounts do not make an otherwise complete capture partial. Symbolic links are measured without following them. An unexpected unreadable path inside these roots makes the capture incomplete; the warning includes example paths and no daily record is written.

The scanner materializes five levels below each root, continues materializing large directories (`>= 20 MB`) down to eight levels as deep hotspots, and still sums all deeper content. History stores compact JSON directory summaries and application aggregates. In the analysis UI, `SpaceAttributionEngine` retroactively partitions scanned directories into four disjoint categories (applications, developer/AI toolchains, suspected residue & Trash, and personal/workspace directories), collapses single-chain ancestor paths to their deepest growth hotspot, reconciles scanned-directory delta against volume delta, supports previous-record / 7-day / 30-day / custom-date comparison windows, and powers an interactive hierarchical Directory Delta Tree. Settings also offers an opt-in toggle for per-user `/var/folders` Darwin cache and temporary directories.

Production directory and application sizes use file allocated blocks (`lstat.st_blocks × 512`), not logical lengths. This prevents sparse virtual disks such as Docker.raw from being reported at their virtual capacity. Directory metadata is not attributed and hard-link/APFS clone/shared-block ownership is not reconciled, so aggregates are file-allocation estimates rather than uniquely owned physical blocks. The scanner retains logical mode for old regression fixtures; production explicitly selects allocated mode. Volume usage comes from total capacity minus raw free capacity (`availableSize`). The live overview separately shows the system estimate for important usage as usable capacity including space macOS can reclaim. A missing estimate or one outside the raw-free-to-total range falls back to explicitly labeled raw free space. Scan records still store the capacity measured during capture. The detail section compares used space between the two recorded timestamps, and the daily trend uses recorded values. These have different scopes and accounting semantics; the UI does not claim they reconcile. Complete data-volume coverage, configurable path exclusions, shared-block reconciliation, and multiple-volume selection remain outside this version.

## Application attribution and comparison

`UsageAnalysisService` discovers outer `.app` bundles in the scanned tree and reads their bundle identifiers. It attributes the program bundle and direct children of Library's Application Support, Caches, Containers, Logs, Preferences, and Saved Application State folders when their identifier matches. Application Support may also match a unique application filename; the detail lists that weaker matching reason. It does not follow a generic substring or prefix rule.

Matched subtrees are consumed once, so nested helpers or files do not multiply an application's total. Shared containers, ambiguous names, downloads and other unmatched data remain visible in the directory view. Attribution is a directory association, not evidence of which process wrote a file. Installing/uninstalling an application can change attribution; use the directory view to investigate the underlying paths.

New snapshots have optional `source` and `analysis` fields. Analysis contains its version, volume identity, sorted scan roots, measurement/depth signature, start time, and stable application/path identifiers. Directory identity is path based, so a rename appears as a removed and a new path; it is not a physical-write claim. Application identity is its bundle ID. The random browsing `DiskItem.id` is not used for comparison.

Comparison requires the same volume, scope, analysis version, and measurement signature. New allocated records use `allocated-bytes-v3-depth5-same-device`. Earlier `allocated-bytes-v2-depth5` records remain readable but are not compared with the new filesystem-boundary scope. Previous `logical-bytes-v1-depth5` records also remain readable and show an explicit old-measurement warning. They are not compared as application/directory growth. New and removed entries get signed deltas only when a complete comparable prior day exists. A first baseline has no delta. The latest manual capture may be shown in the overview, but daily charts continue to use automatic records. Legacy records remain readable and retain their total-usage history; absent application detail is not fabricated.

## Source map

- `DiskHogApp.swift`: one shared recorder, immediate bootstrap, menu bar and analysis window.
- `Services/SnapshotScheduler.swift`: task ownership, activity, pause, retry, permission and persistence checks.
- `Services/RecordingSettings.swift`: injected login-item adapter and actual system status.
- `Services/UsageAnalysisService.swift`: complete capture and application attribution.
- `Models/UsageAnalysis.swift`: aggregates and comparable cross-day changes.
- `Models/DiskSnapshot.swift`, `Services/StorageService.swift`: additive JSON schema and separate manual/baseline persistence.
- `Views/GrowthDashboardView.swift`: production overview, detail, directory list, settings and deterministic samples.

The previous `DiskUsageViewModel`, `StatisticsViewModel` and their screens remain for legacy previews/tests. Normal production dependencies select the new growth workspace. `--ui-testing-growth` selects these same new views with in-memory samples, disabled scan/login controls and no background scheduler.

## Validation

See [Testing Guide](TESTING_GUIDE.md) for commands and [October 26 validation](validation/2026-10-26-daily-recording.md) for executed checks and remaining manual checks. A successful sample-data UI test does not validate real Full Disk Access or login startup.

For real-mode verification, launch the built executable with `--open-analysis`. This opens the normal permission-gated analysis window without sample data, in-memory storage, or permission bypass. See [real-scan verification](validation/2026-10-26-real-scan.md).
