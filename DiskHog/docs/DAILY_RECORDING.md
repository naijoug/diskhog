# Daily recording and growth analysis

Implemented in the October 26, 2026 working-tree change. This describes the implementation, not a signed-release or real-permission certification.

## User experience

The menu bar and analysis window share one live capacity reading for the home volume. Opening, revealing or focusing either surface requests a fresh reading, even when today already has a baseline or automatic recording is paused. Visible surfaces also refresh on wake and about every 30 seconds. These reads do not enumerate directories or write history. Both surfaces show the measurement time and retain the last successful reading with a warning if a refresh fails. **打开空间分析** opens a resizable window with **概览**, **目录**, and **设置**. The overview shows volume totals, a daily trend, and application/directory rankings for growth, current size, and released space. Click **增长率** to sort comparable entries by relative growth. Both sort directions place newly measured growth from zero and unavailable rates after numeric values. Details show signed bytes per day based on the actual time between the selected measurements, alongside the comparison dates and associated paths.

Automatic recording is enabled for the running app by default. The user must enable **登录时启动** in Settings to start the menu bar process on subsequent logins. This uses `SMAppService.mainApp`; system approval/status is shown rather than assumed. Closing the analysis window does not terminate the process. **退出 DiskHog** stops recording until the app is launched again; this is not a separate always-running helper.

### Compare two scans in one window

1. Click **扫描** before installing software or running a build. Wait for the scan to finish and check its timestamp. You can also use the latest complete automatic record.
2. Click **固定起点**. This keeps the displayed record in memory until you clear it or close the analysis window. Keep the window open while you work.
3. Click **扫描** again. Check **目录净变**, open a ranking row to compare sizes and timestamps, or switch to **目录** to drill down. **导出 CSV** uses the same pair. Intervals under 24 hours omit the daily rate.
4. Click a history period to inspect daily changes and **与起点对比** to return. **清除起点** releases the record and restores the last history selection.

The pinned comparison uses the latest complete result. A failed or canceled scan leaves the last successful result in place, so check both timestamps. A change in volume, scan roots, analysis version or measurement method prevents comparison with the pin. The app waits for a compatible later record and disables comparison export in the meantime. The pin creates no additional file and has no effect on automatic baselines, alerts or the capacity timeline.

### Recent growth patterns

Open an item in **空间排行** to see its recent net change and the two measurements surrounding its largest positive jump. The lightning bolt (**近期突增**) filters the overview to items whose growth was concentrated in one interval. The ranking columns and CSV still compare the selected pair, so a recent spike can have zero change since yesterday.

The analysis uses the displayed record and up to six earlier comparable automatic records on consecutive local calendar days. A manual preview can be the endpoint. Missing days or unavailable measurements break the run. With fewer than four readings, the chart remains available and the detail explains the missing evidence. Pinned comparisons show only their two measurements.

| Pattern | Rule, in evaluation order |
| --- | --- |
| 近期突增 | Net growth is at least 50 MiB and one interval accounts for at least 70% of all positive changes. |
| 基本稳定 | The difference between the highest and lowest measurements is under 5 MiB. |
| 持续增长 / 持续缩小 | Every step gains or loses at least 5 MiB in the same direction. |
| 波动 | Other measured sequences. |

The flame filter counts successive increases of at least 5 MiB across available observations. A streak can span missing days. The pattern classifier requires consecutive days and uses the latest interval in a tie for the largest gain.

### Using growth reports

- **增长提醒** — Click a bell in an application or tool detail, or on a directory row. Set the net increase in decimal MB. Each successful automatic save compares against the immediately preceding automatic record. Manual scans, first records and incompatible pairs cannot trigger a watch. Below level five, a missing baseline directory may have been too small to record, so it cannot justify a growth alert. The toolbar bell lists each watch and its latest hit. The app keeps these locally across launches. System notifications are opt-in.
- **DerivedData 项目** — Xcode details group direct DerivedData folders by the workspace path recorded in their `info.plist` during capture. Unidentified data remains in **未识别项目**. These bytes are already included in the Xcode total. Project deltas require comparable evidence from both snapshots. Older records retain tool-level comparisons.
- **导出 CSV** — Export all matching rows in the displayed sort order, including matches beyond the 120-row limit. Each row includes timestamps, roots, metric and byte counts. The first record leaves baseline and change blank. Check the scan paths before sharing a file.
- **占父目录** — Each bar uses the full current parent size, including siblings hidden by filters. A missing or zero parent size hides the bar.
- **余量估算** — Choose a threshold in GB. The estimate starts at the displayed capture and uses raw free space for the same volume, capacity and measurement scope. It includes at most one reading per local day over the preceding 14 days. Earlier days use automatic records. A prediction requires at least eight observations spanning seven days, with gaps of at most three days and a stable decline. The card limits projections to 14 days and explains when the readings cannot support an estimate.

## Scheduling and persistence

- The App initializer eagerly constructs `AppBootstrap` before passing it to `StateObject`; this avoids MenuBarExtra laziness delaying the shared `SnapshotScheduler` until the menu opens. Bootstrap starts recording independently of view presentation.
- Production listens for workspace wake, screen wake, session activity, app activation, and calendar day rollover (`NSCalendarDayChanged`). A one-minute `.common`-mode date check covers an awake session that crosses midnight; it does not scan once per minute. Active scans hold a `userInitiatedAllowingIdleSystemSleep` activity token so App Nap does not throttle background filesystem I/O while still permitting idle system sleep, and automatic/sudden app termination is disabled in `Info.plist`.
- At most one task is in flight. Automatic scans require enabled recording, Full Disk Access, and no automatic baseline for the current local calendar date. Manual requests share the same task owner.
- Entering system sleep (`willSleep`) or leaving the user session (`sessionDidResignActive`) cancels an active scan; display-only sleep (`screensDidSleep`) does not cancel or block daily recording while the Mac remains awake. Automatic scan failures back off exponentially within the same calendar day (`15 minutes`, `1 hour`, `4 hours`), pausing automatic retries after the fourth failure until day rollover, a successful manual capture, or a recording/scope setting change. Explicit manual requests can retry immediately.
- Cancellation, lost permission, a date boundary crossed during scanning, or incomplete coverage prevents a history write.
- `snapshot_yyyy-MM-dd.json` holds the first complete automatic baseline for the day. Later automatic/legacy writes cannot overwrite it. `latest_manual.json` holds only the newest manual record and does not satisfy the automatic daily requirement.
- Production history loading, JSON encoding, writes and retention run off the main actor. Background scheduling retains lightweight snapshot summaries in memory while `SpaceInsightsCoordinator` hydrates `current`, `baseline`, and shallow historical series on demand when the analysis window is open and releases its report cache when closed. Standard directory entries omit redundant location/name fields in new JSON while older verbose JSON remains directly readable.
- Successful writes trigger 90-day retention. A retention failure is reported as a cleanup warning, not as a failed scan.
- No snapshots are invented for days without use. The default daily comparison uses the previous comparable automatic day, which may be earlier than yesterday. A pinned comparison can use two manual scans on the same day.

## Scope and measurement

Default scan roots are the current home directory (including hidden items and personal Library) and `/Applications`. Settings exposes **系统 /Library** as an opt-in. This avoids root-protected system services preventing a complete personal-data baseline. Default captures traverse smaller and opt-in roots (`/var/folders` caches, `/Library`, `/Applications`) before the home directory so unrecoverable root errors fail fast while keeping `UsageAnalysis.scope` sorted. During traversal, directories/files owned by another UID whose POSIX mode bits or ACLs (`EACCES`) deny access to the current user (e.g., `0700 root`/daemon folders), empty current-user directories whose own owner mode bits deny read/search (e.g., `0000` sandbox cache placeholders whose `getattrlist` `ATTR_DIR_ENTRYCOUNT` is `0`), kernel DataVault/SIP paths (`lstat` returning `EPERM`, or `EPERM` on directory/file access when live Full Disk Access is already active), and ephemeral files that vanish (`ENOENT`) mid-scan beneath a root are ignored rather than counted as missing coverage, while non-empty unreadable current-user paths or TCC-protected paths without Full Disk Access still make the capture incomplete. Scope changes apply to a subsequent manual capture and the next daily baseline; the existing daily baseline stays immutable. This is explicitly shown in the UI. Other users, protected system areas, and external volumes are not included. Both recursive scanning and the deep size enumerator compare filesystem device IDs to the scan root and prune nested mounts before reading their contents. Excluded mounts do not make an otherwise complete capture partial. Symbolic links are measured without following them. An unexpected unreadable path inside these roots makes the capture incomplete; the overview warning expands to show this attempt’s time, source, and roots in scan order. Expand a partially read root to inspect all reported paths. Capacity, permission recheck, and storage failures are labeled by stage. These diagnostics stay in memory.

The scanner materializes five levels below each root, continues materializing large directories (`>= 20 MiB`) down to eight levels as deep hotspots, and still sums all deeper content. History stores compact JSON directory summaries and application aggregates. In the analysis UI, `SpaceAttributionEngine` retroactively partitions scanned directories into four disjoint categories (applications, developer/AI toolchains, suspected residue & Trash, and personal/workspace directories), collapses single-chain ancestor paths to their deepest growth hotspot, reconciles scanned-directory delta against volume delta, supports previous-record / 7-day / 30-day / custom-date / pinned comparisons, and powers an interactive hierarchical Directory Delta Tree. Settings also offers an opt-in toggle for per-user `/var/folders` Darwin cache and temporary directories.

Production directory and application sizes use file allocated blocks (`lstat.st_blocks × 512`), not logical lengths. This prevents sparse virtual disks such as Docker.raw from being reported at their virtual capacity. Directory metadata is not attributed and hard-link/APFS clone/shared-block ownership is not reconciled, so aggregates are file-allocation estimates rather than uniquely owned physical blocks. The scanner retains logical mode for old regression fixtures; production explicitly selects allocated mode. Volume usage comes from total capacity minus raw free capacity (`availableSize`). The live overview separately shows the system estimate for important usage as usable capacity including space macOS can reclaim. A missing estimate or one outside the raw-free-to-total range falls back to explicitly labeled raw free space. Scan records still store the capacity measured during capture. The detail section compares used space between the two recorded timestamps, and the daily trend uses recorded values. These have different scopes and accounting semantics; the UI does not claim they reconcile. Complete data-volume coverage, configurable path exclusions, shared-block reconciliation, and multiple-volume selection remain outside this version.

## Application attribution and comparison

`UsageAnalysisService` discovers outer `.app` bundles in the scanned tree and reads their bundle identifiers. It attributes the program bundle and direct children of Library's Application Support, Caches, Containers, Logs, Preferences, and Saved Application State folders when their identifier matches. Application Support may also match a unique application filename; the detail lists that weaker matching reason. It does not follow a generic substring or prefix rule.

Matched subtrees are consumed once, so nested helpers or files do not multiply an application's total. Shared containers, ambiguous names, downloads and other unmatched data remain visible in the directory view. Attribution is a directory association, not evidence of which process wrote a file. Installing/uninstalling an application can change attribution; use the directory view to investigate the underlying paths.

New snapshots have optional `source` and `analysis` fields. Analysis contains its version, volume identity, sorted scan roots, measurement/depth signature, start time, and stable application/path identifiers. Directory identity is path based, so a rename appears as a removed and a new path; it is not a physical-write claim. Application identity is its bundle ID. The random browsing `DiskItem.id` is not used for comparison.

Comparison requires the same volume, scope, analysis version, and measurement signature. New allocated records use `allocated-bytes-v3-depth5-same-device`. Earlier `allocated-bytes-v2-depth5` records remain readable but are not compared with the new filesystem-boundary scope. Previous `logical-bytes-v1-depth5` records also remain readable and show an explicit old-measurement warning. They are not compared as application/directory growth. New and removed entries need a complete comparable earlier record, which may be a pinned scan from the same day. A first baseline has no delta. The latest manual capture may be shown in the overview, but daily charts continue to use automatic records. Legacy records remain readable and retain their total-usage history; absent application detail is not fabricated.

## Source map

- `DiskHogApp.swift`: one shared recorder, immediate bootstrap, menu bar and analysis window.
- `Services/SnapshotScheduler.swift`: task ownership, activity, pause, retry, permission and persistence checks.
- `Services/RecordingSettings.swift`: injected login-item adapter and actual system status.
- `Services/UsageAnalysisService.swift`: complete capture and application attribution.
- `Models/UsageAnalysis.swift`: aggregates and comparable cross-day changes.
- `Models/DiskSnapshot.swift`, `Services/StorageService.swift`: additive JSON schema and separate manual/baseline persistence.
- `Views/GrowthDashboardView.swift`: production workspace and deterministic samples. `GrowthOverviewView.swift` presents rankings and diagnostics, and `GrowthCulpritViews.swift` presents rows and comparison details.

The previous `DiskUsageViewModel`, `StatisticsViewModel` and their screens remain for legacy previews/tests. Normal production dependencies select the new growth workspace. `--ui-testing-growth` selects these same new views with in-memory samples and automatic recording off. The optional `--ui-testing-growth-pin` fixture simulates the second scan in memory.

## Validation

See [Testing Guide](TESTING_GUIDE.md) for commands and [October 26 validation](validation/2026-10-26-daily-recording.md) for executed checks and remaining manual checks. A successful sample-data UI test does not validate real Full Disk Access or login startup.

For real-mode verification, launch the built executable with `--open-analysis`. This opens the normal permission-gated analysis window without sample data, in-memory storage, or permission bypass. See [real-scan verification](validation/2026-10-26-real-scan.md).
