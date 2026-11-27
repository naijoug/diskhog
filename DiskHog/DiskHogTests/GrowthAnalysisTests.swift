import XCTest
@testable import DiskHog

final class GrowthAnalysisTests: XCTestCase {
    private let home = URL(fileURLWithPath: "/Users/fixture")
    private let app = InstalledApplication(bundleID: "com.example.Editor", name: "Editor", path: "/Applications/Editor.app")
    private func item(_ path: String, size: Int64, children: [DiskItem]? = nil) -> DiskItem {
        DiskItem(name: URL(fileURLWithPath: path).lastPathComponent, path: URL(fileURLWithPath: path), size: size,
                 isDirectory: true, children: children, lastModified: Date())
    }
    private func analysis(_ entries: [UsageEntry], scope: [String] = ["/Users/fixture"]) -> UsageAnalysis {
        UsageAnalysis(version: 1, volumeID: "disk", scope: scope, metric: "logical", startedAt: Date(), entries: entries)
    }
    private func entry(_ id: String, size: Int64) -> UsageEntry {
        UsageEntry(id: id, name: id, kind: .directory, size: size, locations: [.init(path: id, size: size, reason: "目录")])
    }
    private func snapshot(_ day: Int, entries: [UsageEntry], source: DiskSnapshot.Source = .automatic,
                          scope: [String] = ["/Users/fixture"]) -> DiskSnapshot {
        DiskSnapshot(date: Calendar.current.date(byAdding: .day, value: day, to: Date())!, totalSize: 10000,
                     availableSize: 5000, topItems: [], source: source, analysis: analysis(entries, scope: scope))
    }

    func testAttributionMergesBundleCacheAndContainerWithoutDoubleCountingChildren() throws {
        let paths = [app.path, home.path + "/Library/Caches/" + app.bundleID, home.path + "/Library/Containers/" + app.bundleID]
        let items = paths.map { item($0, size: 100, children: [item($0 + "/nested", size: 100)]) }
        let result = UsageAnalysisService.analyze(items: items, applications: [app], home: home,
                                                  scope: [home.path], volumeID: "disk", startedAt: Date())
        let application = try XCTUnwrap(result.entries.first { $0.kind == .application })
        XCTAssertEqual(application.size, 300)
        XCTAssertEqual(application.locations.count, 3)
        XCTAssertEqual(result.entries.filter { $0.kind == .directory }.count, 6)
    }

    func testSharedUnknownAndAmbiguousNamesAreNotAssignedToAnApplication() {
        let items = [item(home.path + "/Library/Group Containers/shared", size: 100),
                     item(home.path + "/Library/Application Support/Editor", size: 100),
                     item(home.path + "/Downloads/Editor", size: 100),
                     item(home.path + "/Library/Caches/com.example.EditorExtra", size: 100)]
        let other = InstalledApplication(bundleID: "other.editor", name: "Editor", path: "/Applications/Other.app")
        let result = UsageAnalysisService.analyze(items: items, applications: [app, other], home: home,
                                                  scope: [home.path], volumeID: "disk", startedAt: Date())
        XCTAssertTrue(result.entries.allSatisfy { $0.kind == .directory })
        XCTAssertEqual(result.entries.count, 4)
    }

    func testComparisonIncludesNewRemovedAndShrinkingDirectoriesAcrossMissingDays() throws {
        let before = snapshot(-3, entries: [entry("removed", size: 80), entry("shrink", size: 100)])
        let current = snapshot(0, entries: [entry("new", size: 60), entry("shrink", size: 20)])
        let result = UsageComparison.make(current: current, history: [current, before])
        XCTAssertEqual(result.previous?.id, before.id)
        let deltas = Dictionary(uniqueKeysWithValues: result.changes.map { ($0.id, $0.delta) })
        XCTAssertEqual(deltas["removed"]!, -80)
        XCTAssertEqual(deltas["shrink"]!, -80)
        XCTAssertEqual(deltas["new"]!, 60)
    }

    func testComparisonIgnoresManualSameDayLegacyAndIncompatibleHistory() {
        let valid = snapshot(-5, entries: [entry("x", size: 100)])
        let manual = snapshot(-1, entries: [entry("x", size: 999)], source: .manual)
        let incompatible = snapshot(-2, entries: [entry("x", size: 999)], scope: ["/other"])
        let sameDay = snapshot(0, entries: [entry("x", size: 999)])
        let current = snapshot(0, entries: [entry("x", size: 120)], source: .manual)
        let legacy = DiskSnapshot(date: Date().addingTimeInterval(-86400), totalSize: 10, availableSize: 5, topItems: [])
        let result = UsageComparison.make(current: current, history: [legacy, manual, sameDay, incompatible, valid])
        XCTAssertEqual(result.previous?.id, valid.id)
        XCTAssertEqual(result.changes.first?.delta, 20)
    }

    func testVolumeBoundaryChangeStartsANewComparableBaseline() {
        let entries = [entry("x", size: 120)]
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: Date())!
        let oldAnalysis = UsageAnalysis(version: 1, volumeID: "disk", scope: [home.path],
            metric: "allocated-bytes-v2-depth5", startedAt: yesterday, entries: entries)
        let newAnalysis = UsageAnalysis(version: 1, volumeID: "disk", scope: [home.path],
            metric: "allocated-bytes-v3-depth5-same-device", startedAt: Date(), entries: entries)
        let old = DiskSnapshot(date: yesterday, totalSize: 100, availableSize: 30, topItems: [], source: .automatic, analysis: oldAnalysis)
        let current = DiskSnapshot(date: Date(), totalSize: 100, availableSize: 30, topItems: [], source: .automatic, analysis: newAnalysis)
        XCTAssertNil(UsageComparison.make(current: current, history: [old]).previous)
        let compatible = DiskSnapshot(date: yesterday, totalSize: 100, availableSize: 30, topItems: [], source: .automatic, analysis: newAnalysis)
        XCTAssertEqual(UsageComparison.make(current: current, history: [compatible, old]).previous?.id, compatible.id)
    }

    func testFirstBaselineDoesNotInventZeroGrowth() {
        let current = snapshot(0, entries: [entry("x", size: 120)])
        let result = UsageComparison.make(current: current, history: [current])
        XCTAssertNil(result.previous)
        XCTAssertNil(result.changes.first?.delta)
    }

    func testJSONCompatibilityAndManualRecordDoesNotOverwriteDailyBaseline() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storage = try StorageService(appSupportDirectory: directory)
        let baseline = snapshot(0, entries: [entry("x", size: 100)])
        let otherBaseline = snapshot(0, entries: [entry("x", size: 200)])
        let manual = snapshot(0, entries: [entry("x", size: 300)], source: .manual)
        try storage.saveSnapshot(baseline)
        try storage.saveSnapshot(otherBaseline)
        try storage.saveSnapshot(manual)
        try storage.saveSnapshot(snapshot(0, entries: [entry("x", size: 400)], source: .manual))
        let records = try storage.loadSnapshots()
        XCTAssertEqual(records.count, 2)
        XCTAssertEqual(records.first { $0.source == .automatic }?.id, baseline.id)
        XCTAssertEqual(records.first { $0.source == .manual }?.analysis?.entries.first?.size, 400)
        let data = Data("{\"id\":\"00000000-0000-0000-0000-000000000001\",\"date\":0,\"totalSize\":10,\"availableSize\":5,\"topItems\":[]}".utf8)
        let old = try JSONDecoder().decode(DiskSnapshot.self, from: data)
        XCTAssertNil(old.analysis)
        XCTAssertNil(old.source)
    }

    @MainActor
    func testAutomaticRecordingDeduplicatesActivityAndManualScanPreservesBaseline() async throws {
        let storage = InMemoryStorageService()
        let scanner = StorageServiceTests.MockDiskScanService()
        let root = FileManager.default.temporaryDirectory.standardizedFileURL.resolvingSymlinksInPath()
        scanner.scannedItems[root] = .success(item(root.path, size: 50))
        let capture = UsageCaptureService(scanner: scanner, home: root, roots: [root])
        let scheduler = SnapshotScheduler(storageService: storage, scanService: scanner,
            permissionManager: StorageServiceTests.MockPermissionManager(), captureService: capture)
        defer { scheduler.stop() }
        scheduler.start(createImmediately: true)
        await scheduler.snapshotTask?.value
        let baseline = try XCTUnwrap(storage.loadSnapshots().first)
        XCTAssertEqual(baseline.source, .automatic)
        scheduler.handleActivity()
        await scheduler.snapshotTask?.value
        XCTAssertEqual(scanner.scanCalls, 1)
        scheduler.scanNow()
        await scheduler.snapshotTask?.value
        XCTAssertEqual(scanner.scanCalls, 2)
        XCTAssertEqual(try storage.loadSnapshots().count, 2)
        XCTAssertEqual(try storage.loadSnapshots().first { $0.source == .automatic }?.id, baseline.id)
    }

    @MainActor
    func testPartialCaptureNeverCreatesHistoryAndRetainsPreviousResult() async throws {
        let storage = InMemoryStorageService()
        let previous = snapshot(-1, entries: [entry("x", size: 100)])
        try storage.saveSnapshot(previous)
        let scanner = StorageServiceTests.MockDiskScanService()
        let root = FileManager.default.temporaryDirectory.standardizedFileURL.resolvingSymlinksInPath()
        scanner.scannedReports[root] = .success(DiskScanReport(item: item(root.path, size: 50), skippedPaths: [root.path + "/denied"]))
        let scheduler = SnapshotScheduler(storageService: storage, scanService: scanner,
            permissionManager: StorageServiceTests.MockPermissionManager(), captureService: UsageCaptureService(scanner: scanner, home: root, roots: [root]))
        defer { scheduler.stop() }
        scheduler.start(createImmediately: true)
        await scheduler.snapshotTask?.value
        XCTAssertEqual(try storage.loadSnapshots().map(\.id), [previous.id])
        XCTAssertEqual(scheduler.latestSnapshot?.id, previous.id)
        XCTAssertNotNil(scheduler.errorMessage)
        scheduler.handleActivity()
        XCTAssertNil(scheduler.snapshotTask, "Automatic retries must respect the backoff")
    }

    @MainActor
    func testPausedRecordingDoesNotScanOnActivityButAllowsManualCapture() async throws {
        let scanner = StorageServiceTests.MockDiskScanService()
        let root = FileManager.default.temporaryDirectory.standardizedFileURL.resolvingSymlinksInPath()
        scanner.scannedItems[root] = .success(item(root.path, size: 50))
        let scheduler = SnapshotScheduler(storageService: InMemoryStorageService(), scanService: scanner,
            permissionManager: StorageServiceTests.MockPermissionManager(), captureService: UsageCaptureService(scanner: scanner, home: root, roots: [root]))
        defer { scheduler.stop() }
        scheduler.setAutomaticEnabled(false)
        scheduler.start(createImmediately: true)
        scheduler.handleActivity()
        XCTAssertNil(scheduler.snapshotTask)
        scheduler.scanNow()
        await scheduler.snapshotTask?.value
        XCTAssertEqual(scanner.scanCalls, 1)
        XCTAssertEqual(scheduler.latestSnapshot?.source, .manual)
    }
    @MainActor
    func testNextActiveDayCreatesOneNewBaselineWithInjectedClock() async throws {
        var currentDate = Date()
        let storage = InMemoryStorageService()
        let scanner = StorageServiceTests.MockDiskScanService()
        let root = FileManager.default.temporaryDirectory.standardizedFileURL.resolvingSymlinksInPath()
        scanner.scannedItems[root] = .success(item(root.path, size: 50))
        let capture = UsageCaptureService(scanner: scanner, home: root, roots: [root], now: { currentDate })
        let scheduler = SnapshotScheduler(storageService: storage, scanService: scanner,
            permissionManager: StorageServiceTests.MockPermissionManager(), captureService: capture, now: { currentDate })
        defer { scheduler.stop() }
        scheduler.start(createImmediately: true)
        await scheduler.snapshotTask?.value
        currentDate = Calendar.current.date(byAdding: .day, value: 2, to: currentDate)!
        scheduler.handleActivity()
        await scheduler.snapshotTask?.value
        scheduler.handleActivity()
        await scheduler.snapshotTask?.value
        XCTAssertEqual(scanner.scanCalls, 2)
        XCTAssertEqual(try storage.loadSnapshots().count, 2)
        XCTAssertTrue(Calendar.current.isDate(try XCTUnwrap(storage.loadSnapshots().first).date, inSameDayAs: currentDate))
    }

    @MainActor
    func testCancelledModernCaptureCannotSaveLateResults() async throws {
        let storage = InMemoryStorageService()
        let scanner = StorageServiceTests.MockDiskScanService()
        let root = FileManager.default.temporaryDirectory.standardizedFileURL.resolvingSymlinksInPath()
        scanner.scannedItems[root] = .success(item(root.path, size: 50))
        scanner.suspendScans = true
        let started = expectation(description: "scan started")
        scanner.onScanStarted = { started.fulfill() }
        let scheduler = SnapshotScheduler(storageService: storage, scanService: scanner,
            permissionManager: StorageServiceTests.MockPermissionManager(), captureService: UsageCaptureService(scanner: scanner, home: root, roots: [root]))
        defer { scheduler.stop() }
        scheduler.start(createImmediately: true)
        let task = try XCTUnwrap(scheduler.snapshotTask)
        await fulfillment(of: [started], timeout: 2)
        scheduler.cancelScan()
        scanner.resumeNextScan()
        await task.value
        XCTAssertTrue(try storage.loadSnapshots().isEmpty)
        XCTAssertFalse(scheduler.isScanning)
        XCTAssertTrue(scheduler.latestItems.isEmpty)
    }

    @MainActor
    func testAutomaticPreferenceSurvivesRestartWithoutTouchingStandardDefaults() {
        let suite = "DiskHogGrowthTests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let scanner = StorageServiceTests.MockDiskScanService()
        let first = SnapshotScheduler(storageService: InMemoryStorageService(), scanService: scanner, defaults: defaults)
        first.setAutomaticEnabled(false)
        let second = SnapshotScheduler(storageService: InMemoryStorageService(), scanService: scanner, defaults: defaults)
        XCTAssertFalse(second.automaticEnabled)
    }

    @MainActor
    func testLoginRegistrationFailureKeepsActualSystemState() {
        final class FailingLoginManager: LoginItemManaging {
            var isEnabled = false
            var needsApproval = false
            func setEnabled(_ enabled: Bool) throws { throw DiskHogError.invalidPath }
        }
        let settings = RecordingSettings(manager: FailingLoginManager())
        settings.setLoginEnabled(true)
        XCTAssertFalse(settings.loginEnabled)
        XCTAssertNotNil(settings.error)
    }

    @MainActor
    func testRealFilesystemCapturesAppGrowthAcrossDaysWithoutOpeningAView() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("DiskHogGrowth-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let home = root.appendingPathComponent("User")
        let apps = root.appendingPathComponent("Applications")
        let contents = apps.appendingPathComponent("Editor.app/Contents")
        let cache = home.appendingPathComponent("Library/Caches/com.example.Editor")
        for directory in [contents, cache] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        let info: [String: Any] = ["CFBundleIdentifier": "com.example.Editor", "CFBundleName": "Editor", "CFBundlePackageType": "APPL"]
        let plist = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try plist.write(to: contents.appendingPathComponent("Info.plist"))
        try Data(repeating: 1, count: 500).write(to: contents.appendingPathComponent("payload"))
        let cacheFile = cache.appendingPathComponent("data.bin")
        try Data(repeating: 1, count: 100).write(to: cacheFile)
        var date = Calendar.current.date(byAdding: .day, value: -1, to: Date())!
        let scanner = DiskScanService(homeDirectory: home)
        let storage = try StorageService(appSupportDirectory: root.appendingPathComponent("History"))
        let capture = UsageCaptureService(scanner: scanner, home: home, roots: [home, apps], now: { date })
        let scheduler = SnapshotScheduler(storageService: storage, scanService: scanner,
            permissionManager: StorageServiceTests.MockPermissionManager(), captureService: capture, now: { date })
        defer { scheduler.stop() }
        scheduler.start(createImmediately: true)
        await scheduler.snapshotTask?.value
        XCTAssertNil(scheduler.errorMessage)
        XCTAssertEqual(try storage.loadSnapshots().count, 1)
        try Data(repeating: 2, count: 300).write(to: cacheFile)
        date = Calendar.current.date(byAdding: .day, value: 1, to: date)!
        scheduler.handleActivity()
        await scheduler.snapshotTask?.value
        XCTAssertNil(scheduler.errorMessage)
        let history = try storage.loadSnapshots()
        XCTAssertEqual(history.count, 2)
        let current = try XCTUnwrap(history.first)
        let comparison = UsageComparison.make(current: current, history: history)
        let appChange = try XCTUnwrap(comparison.changes.first { $0.entry.kind == .application })
        XCTAssertEqual(appChange.entry.name, "Editor")
        XCTAssertEqual(appChange.delta, 200, "Matched locations: \(appChange.entry.locations)")
        XCTAssertEqual(appChange.entry.locations.count, 2)
        XCTAssertEqual(comparison.changes.first { $0.id == "directory:" + cache.standardizedFileURL.resolvingSymlinksInPath().path }?.delta, 200)
    }

    @MainActor
    func testRetentionFailureDoesNotReportSuccessfulBaselineAsFailedScan() async throws {
        final class Storage: SnapshotStoring {
            let base = InMemoryStorageService()
            func saveSnapshot(_ snapshot: DiskSnapshot) throws { try base.saveSnapshot(snapshot) }
            func loadSnapshots() throws -> [DiskSnapshot] { try base.loadSnapshots() }
            func deleteOldSnapshots(olderThan days: Int) throws { throw DiskHogError.invalidPath }
            func getLatestSnapshot() -> DiskSnapshot? { base.getLatestSnapshot() }
        }
        let storage = Storage()
        let scanner = StorageServiceTests.MockDiskScanService()
        let root = FileManager.default.temporaryDirectory.standardizedFileURL.resolvingSymlinksInPath()
        scanner.scannedItems[root] = .success(item(root.path, size: 50))
        let scheduler = SnapshotScheduler(storageService: storage, scanService: scanner,
            permissionManager: StorageServiceTests.MockPermissionManager(), captureService: UsageCaptureService(scanner: scanner, home: root, roots: [root]))
        defer { scheduler.stop() }
        scheduler.start(createImmediately: true)
        await scheduler.snapshotTask?.value
        XCTAssertEqual(try storage.loadSnapshots().count, 1)
        XCTAssertEqual(scheduler.status, "今日已记录")
        XCTAssertTrue(scheduler.errorMessage?.contains("记录已保存") == true)
    }

    func testCapacityEstimateRoundTripsWithoutChangingRawFreeOrLegacyDecoding() throws {
        let record = DiskSnapshot(date: Date(), totalSize: 1000, availableSize: 200, topItems: [],
                                  availableForImportantUsage: 280)
        let decoded = try JSONDecoder().decode(DiskSnapshot.self, from: JSONEncoder().encode(record))
        XCTAssertEqual(decoded.availableSize, 200)
        XCTAssertEqual(decoded.availableForImportantUsage, 280)
        XCTAssertEqual(decoded.totalSize - decoded.availableSize, 800)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(record)) as? [String: Any])
        json.removeValue(forKey: "availableForImportantUsage")
        let legacy = try JSONDecoder().decode(DiskSnapshot.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(legacy.availableForImportantUsage)
        XCTAssertEqual(legacy.availableSize, 200)
    }

    @MainActor
    func testSharedSystemLibraryIsExplicitOptInAndScopePreferencePersists() {
        let suite = "DiskHogScopeTests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let scanner = StorageServiceTests.MockDiskScanService()
        let capture = UsageCaptureService(scanner: scanner)
        XCTAssertFalse(capture.roots.contains { $0.path == "/Library" })
        XCTAssertTrue(capture.roots.contains { $0.path == "/Applications" })
        let recorder = SnapshotScheduler(storageService: InMemoryStorageService(), scanService: scanner,
                                         captureService: capture, defaults: defaults)
        recorder.setIncludesSharedLibrary(true)
        XCTAssertTrue(capture.roots.contains { $0.path == "/Library" })
        let secondCapture = UsageCaptureService(scanner: scanner)
        let restarted = SnapshotScheduler(storageService: InMemoryStorageService(), scanService: scanner,
                                          captureService: secondCapture, defaults: defaults)
        XCTAssertTrue(restarted.includesSharedLibrary)
        XCTAssertTrue(secondCapture.roots.contains { $0.path == "/Library" })
        restarted.setIncludesSharedLibrary(false)
        XCTAssertFalse(secondCapture.roots.contains { $0.path == "/Library" })
    }

    @MainActor
    func testAllocatedScanCountsSparseFileBlocksAtEveryDisplayDepth() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("DiskHogSparse-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = root.appendingPathComponent("nested/deep")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("disk.raw")
        try Data(repeating: 7, count: 4096).write(to: file)
        let handle = try FileHandle(forWritingTo: file)
        try handle.truncate(atOffset: 256 * 1024 * 1024)
        try handle.close()
        let values = try file.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey])
        let expected = Int64(try XCTUnwrap(values.totalFileAllocatedSize ?? values.fileAllocatedSize))
        XCTAssertLessThan(expected, 1024 * 1024)
        let scanner = DiskScanService(measurement: .allocated)
        for depth in [0, 5] {
            let report = try await scanner.scanDirectoryWithReport(at: root, maxDepth: depth, useCache: false)
            XCTAssertTrue(report.isComplete)
            XCTAssertEqual(report.item.size, expected)
        }
        let capture = try await UsageCaptureService(scanner: scanner, home: root, roots: [root]).capture(startedAt: Date()) { _ in }
        XCTAssertEqual(capture.snapshot.analysis?.metric, "allocated-bytes-v3-depth5-same-device")
        XCTAssertEqual(capture.snapshot.topItems.first?.size, expected)
    }

    @MainActor
    func testAllocatedScanDoesNotFollowSymlinksOrDropBrokenLinks() async throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("DiskHogLinks-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: base) }
        let root = base.appendingPathComponent("scan")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let target = base.appendingPathComponent("outside")
        try Data(repeating: 8, count: 1024 * 1024).write(to: target)
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("link"), withDestinationURL: target)
        try FileManager.default.createSymbolicLink(atPath: root.appendingPathComponent("broken").path, withDestinationPath: "/missing-diskhog-target")
        let scanner = DiskScanService(measurement: .allocated)
        let shallow = try await scanner.scanDirectoryWithReport(at: root, maxDepth: 0, useCache: false)
        let deep = try await scanner.scanDirectoryWithReport(at: root, maxDepth: 5, useCache: false)
        XCTAssertTrue(shallow.isComplete)
        XCTAssertTrue(deep.isComplete)
        XCTAssertEqual(shallow.item.size, deep.item.size)
        XCTAssertLessThan(deep.item.size, 1024 * 1024)
    }

    func testLogicalAndAllocatedHistoryAreNotComparedAsGrowth() {
        let old = snapshot(-1, entries: [entry("disk", size: 1_000_000_000)])
        var current = snapshot(0, entries: [entry("disk", size: 1_000_000)])
        let a = current.analysis!
        current.analysis = UsageAnalysis(version: a.version, volumeID: a.volumeID, scope: a.scope,
                                         metric: "allocated-bytes-v2-depth5", startedAt: a.startedAt, entries: a.entries)
        let comparison = UsageComparison.make(current: current, history: [current, old])
        XCTAssertNil(comparison.previous)
        XCTAssertNil(comparison.changes.first?.delta)
    }

    @MainActor
    func testDisplaySleepDoesNotCancelOrBlockNextDayAutomaticBaselineAndDayRolloverClearsBackoff() async throws {
        var currentDate = Date()
        let storage = InMemoryStorageService()
        let scanner = StorageServiceTests.MockDiskScanService()
        let root = FileManager.default.temporaryDirectory.standardizedFileURL.resolvingSymlinksInPath()
        scanner.scannedReports[root] = .success(DiskScanReport(item: item(root.path, size: 50), skippedPaths: [root.path + "/denied"]))

        let capture = UsageCaptureService(scanner: scanner, home: root, roots: [root], now: { currentDate })
        let scheduler = SnapshotScheduler(
            storageService: storage,
            scanService: scanner,
            permissionManager: StorageServiceTests.MockPermissionManager(),
            captureService: capture,
            observesActivity: true,
            now: { currentDate }
        )
        defer { scheduler.stop() }

        // Day 1 fails right before midnight and sets a 15-minute backoff.
        scheduler.start(createImmediately: true)
        await scheduler.snapshotTask?.value
        XCTAssertNotNil(scheduler.errorMessage)
        XCTAssertTrue(try storage.loadSnapshots().isEmpty)

        // Screen turns off overnight while the Mac stays awake.
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.screensDidSleepNotification, object: nil)
        await Task.yield()

        // Cross into Day 2 (only 2 minutes later, within the old 15-minute window, with display still asleep).
        scanner.scannedReports.removeAll()
        scanner.scannedItems[root] = .success(item(root.path, size: 80))
        currentDate = Calendar.current.date(byAdding: .day, value: 1, to: currentDate)!

        NotificationCenter.default.post(name: .NSCalendarDayChanged, object: nil)
        for _ in 0..<10 where scheduler.snapshotTask == nil {
            await Task.yield()
        }
        await scheduler.snapshotTask?.value

        let saved = try storage.loadSnapshots()
        XCTAssertEqual(saved.count, 1, "Display sleep or prior-day backoff must not block the new day's baseline")
        XCTAssertEqual(saved.first?.source, .automatic)
        XCTAssertNil(scheduler.errorMessage)
    }

    @MainActor
    func testSystemWillSleepCancelsScanButSelfHealsAfterAbortedSleep() async throws {
        var currentDate = Date()
        let storage = InMemoryStorageService()
        let scanner = StorageServiceTests.MockDiskScanService()
        let root = FileManager.default.temporaryDirectory.standardizedFileURL.resolvingSymlinksInPath()
        scanner.scannedItems[root] = .success(item(root.path, size: 50))
        scanner.suspendScans = true
        let started = expectation(description: "scan started")
        scanner.onScanStarted = { started.fulfill() }

        let capture = UsageCaptureService(scanner: scanner, home: root, roots: [root], now: { currentDate })
        let scheduler = SnapshotScheduler(
            storageService: storage,
            scanService: scanner,
            permissionManager: StorageServiceTests.MockPermissionManager(),
            captureService: capture,
            observesActivity: true,
            now: { currentDate }
        )
        defer { scheduler.stop() }

        scheduler.start(createImmediately: true)
        let inFlight = try XCTUnwrap(scheduler.snapshotTask)
        await fulfillment(of: [started], timeout: 2)

        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.willSleepNotification, object: nil)
        for _ in 0..<10 where !inFlight.isCancelled {
            await Task.yield()
        }
        XCTAssertTrue(inFlight.isCancelled)
        scanner.resumeNextScan()
        await inFlight.value
        XCTAssertTrue(try storage.loadSnapshots().isEmpty)

        // Immediately after willSleep (< 60s), timer checks stay suppressed.
        scanner.suspendScans = false
        scheduler.handleActivity()
        XCTAssertNil(scheduler.snapshotTask)

        // After 61s with the system still awake (even without didWake), periodic checks self-heal and record.
        currentDate = currentDate.addingTimeInterval(61)
        scheduler.handleActivity()
        await scheduler.snapshotTask?.value
        XCTAssertEqual(try storage.loadSnapshots().count, 1)
    }

}
