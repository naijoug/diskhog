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
    func testCapacityRefreshWithTodaysBaselineLeavesScannerAndHistoryUntouched() async throws {
        let storage = InMemoryStorageService()
        let baseline = snapshot(0, entries: [entry("fixture", size: 100)])
        try storage.saveSnapshot(baseline)
        let scanner = StorageServiceTests.MockDiskScanService()
        let scheduler = SnapshotScheduler(storageService: storage, scanService: scanner,
            permissionManager: StorageServiceTests.MockPermissionManager(), captureService: UsageCaptureService(scanner: scanner))
        defer { scheduler.stop() }
        scheduler.start(createImmediately: true)
        await scheduler.snapshotTask?.value

        var currentFree: Int64 = 6_000
        var readCount = 0
        let monitor = VolumeCapacityMonitor {
            readCount += 1
            return VolumeCapacity(volumeID: "disk", total: 10_000, free: currentFree,
                                  important: currentFree + 500, measuredAt: Date())
        }
        let first = monitor.refresh()
        await monitor.refresh().value
        await first.value
        XCTAssertEqual(readCount, 1)
        XCTAssertEqual(monitor.latest?.important, 6_500)

        currentFree = 8_000
        scheduler.handleActivity()
        await monitor.refresh().value
        await scheduler.snapshotTask?.value
        XCTAssertEqual(monitor.latest?.important, 8_500)
        XCTAssertEqual(scanner.scanCalls, 0)
        XCTAssertEqual(try storage.loadSnapshots().map(\.id), [baseline.id])
        XCTAssertEqual(scheduler.preparedDashboard?.comparison.current.availableSize, baseline.availableSize)
    }

    @MainActor
    func testCapacityReadFailurePreservesLastReadingAndRecovers() async {
        var shouldFail = true
        let monitor = VolumeCapacityMonitor {
            if shouldFail { throw CocoaError(.fileReadUnknown) }
            return VolumeCapacity(volumeID: "disk", total: 100, free: 40, important: nil, measuredAt: Date())
        }
        await monitor.refresh().value
        XCTAssertNil(monitor.latest)
        XCTAssertTrue(monitor.readFailed)
        shouldFail = false
        await monitor.refresh().value
        XCTAssertEqual(monitor.latest?.free, 40)
        XCTAssertFalse(monitor.readFailed)
        let measuredAt = monitor.latest?.measuredAt
        shouldFail = true
        await monitor.refresh().value
        XCTAssertTrue(monitor.readFailed)
        XCTAssertEqual(monitor.latest?.measuredAt, measuredAt)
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

    func testSpaceAttributionClassifiesAllFourCategoriesWithoutDoubleCounting() throws {
        let userHome = "/Users/fixture"
        let scope = ["/Applications", "/Library", userHome]
        func dirEntry(_ path: String, _ size: Int64) -> UsageEntry {
            UsageEntry(
                id: "directory:" + path,
                name: URL(fileURLWithPath: path).lastPathComponent,
                kind: .directory,
                size: size,
                locations: [.init(path: path, size: size, reason: "目录汇总")]
            )
        }
        let chromeSize: Int64 = 12_000_000_000
        let larkSize: Int64 = 15_000_000_000
        let xcodeSize: Int64 = 20_000_000_000
        let codexSize: Int64 = 22_000_000_000
        let goCacheSize: Int64 = 5_000_000_000
        let trashSize: Int64 = 2_000_000_000
        let orphanSize: Int64 = 3_000_000_000
        let migrationSize: Int64 = 1_000_000_000
        let workspaceSize: Int64 = 10_000_000_000

        let entries: [UsageEntry] = [
            dirEntry(userHome, chromeSize + larkSize + xcodeSize + codexSize + goCacheSize + trashSize + orphanSize + migrationSize + workspaceSize),
            dirEntry(userHome + "/Library", chromeSize + larkSize + xcodeSize + goCacheSize + orphanSize + migrationSize),
            dirEntry(userHome + "/Library/Application Support", chromeSize + larkSize),
            dirEntry(userHome + "/Library/Application Support/Google", chromeSize),
            dirEntry(userHome + "/Library/Application Support/Google/Chrome", chromeSize),
            dirEntry(userHome + "/Library/Application Support/LarkShell", larkSize),
            dirEntry(userHome + "/Library/Developer", xcodeSize),
            dirEntry(userHome + "/Library/Developer/Xcode", xcodeSize),
            dirEntry(userHome + "/Library/Caches", goCacheSize + migrationSize),
            dirEntry(userHome + "/Library/Caches/go-build", goCacheSize),
            dirEntry(userHome + "/Library/Caches/com.example.workbuddy.BundleMigration", migrationSize),
            dirEntry(userHome + "/Library/Containers", orphanSize),
            dirEntry(userHome + "/Library/Containers/com.uninstalled.legacyapp", orphanSize),
            dirEntry(userHome + "/.codex", codexSize),
            dirEntry(userHome + "/.Trash", trashSize),
            dirEntry(userHome + "/Workspace", workspaceSize),
            dirEntry(userHome + "/Workspace/projectA", workspaceSize),
        ]
        let snap = DiskSnapshot(
            date: Date(),
            totalSize: 500_000_000_000,
            availableSize: 200_000_000_000,
            topItems: [],
            source: .automatic,
            analysis: UsageAnalysis(version: 1, volumeID: "disk", scope: scope, metric: "allocated-bytes-v3-depth5-same-device", startedAt: Date(), entries: entries)
        )
        let installed = [
            InstalledApplication(bundleID: "com.google.Chrome", name: "Google Chrome", path: "/Applications/Google Chrome.app"),
            InstalledApplication(bundleID: "com.example.workbuddy", name: "WorkBuddy", path: "/Applications/WorkBuddy.app"),
        ]
        let report = SpaceAttributionEngine.makeReport(current: snap, window: .previousRecord, history: [snap], installedApplications: installed)

        let byName = Dictionary(uniqueKeysWithValues: report.culprits.map { ($0.name, $0) })
        XCTAssertEqual(byName["Google Chrome"]?.category, .application)
        XCTAssertEqual(byName["Google Chrome"]?.currentSize, chromeSize)
        XCTAssertEqual(byName["飞书 (Lark)"]?.category, .application)
        XCTAssertEqual(byName["Xcode 构建与设备支持"]?.category, .developerTool)
        XCTAssertEqual(byName["Codex"]?.category, .developerTool)
        XCTAssertEqual(byName["Go 工具链与构建缓存"]?.category, .developerTool)
        XCTAssertEqual(byName["废纸篓 (.Trash)"]?.category, .residue)
        XCTAssertEqual(byName["com.uninstalled.legacyapp"]?.category, .residue)
        XCTAssertEqual(byName["WorkBuddy 更新备份"]?.category, .residue)
        XCTAssertEqual(byName["Workspace/projectA"]?.category, .workspace)

        // Disjoint invariant: sum of all culprit sizes equals total scanned space without ancestor double-counting.
        let sumCulprits = report.culprits.reduce(Int64(0)) { $0 + $1.currentSize }
        XCTAssertEqual(sumCulprits, report.scannedCurrentTotal)
    }

    func testSpaceAttributionCollapsesSingleChainHotspotsAndComputesSelfDelta() throws {
        let userHome = "/Users/fixture"
        let scope = [userHome]
        func makeSnap(dayOffset: Int, usersSize: Int64) -> DiskSnapshot {
            let date = Calendar.current.date(byAdding: .day, value: dayOffset, to: Date())!
            func d(_ path: String, _ size: Int64) -> UsageEntry {
                UsageEntry(id: "directory:" + path, name: URL(fileURLWithPath: path).lastPathComponent,
                           kind: .directory, size: size, locations: [.init(path: path, size: size, reason: "目录汇总")])
            }
            let entries = [
                d(userHome, usersSize),
                d(userHome + "/Library", usersSize),
                d(userHome + "/Library/Application Support", usersSize),
                d(userHome + "/Library/Application Support/LarkShell", usersSize),
                d(userHome + "/Library/Application Support/LarkShell/aha", usersSize),
                d(userHome + "/Library/Application Support/LarkShell/aha/users", usersSize),
            ]
            return DiskSnapshot(
                date: date,
                totalSize: 500_000_000_000,
                availableSize: 200_000_000_000 - usersSize,
                topItems: [],
                source: .automatic,
                analysis: UsageAnalysis(version: 1, volumeID: "disk", scope: scope, metric: "allocated-bytes-v3-depth5-same-device", startedAt: date, entries: entries)
            )
        }

        let day1 = makeSnap(dayOffset: -1, usersSize: 1_000_000_000)
        let day2 = makeSnap(dayOffset: 0, usersSize: 1_500_000_000)
        let report = SpaceAttributionEngine.makeReport(current: day2, window: .previousRecord, history: [day2, day1], installedApplications: [])

        // Single culprit without ancestor duplication, collapsing hotspot straight to LarkShell/aha/users.
        XCTAssertEqual(report.culprits.count, 1)
        let lark = try XCTUnwrap(report.culprits.first)
        XCTAssertEqual(lark.name, "飞书 (Lark)")
        XCTAssertEqual(lark.delta, 500_000_000)
        XCTAssertEqual(lark.primaryHotspotPath, userHome + "/Library/Application Support/LarkShell/aha/users")
        XCTAssertEqual(lark.primaryHotspotDelta, 500_000_000)

        // Verify selfDelta in DirectoryDeltaNode: intermediate wrappers have 0 selfDelta, leaf has +500 MB.
        let byPath = Dictionary(uniqueKeysWithValues: report.allDirectoryNodes.map { ($0.path, $0) })
        XCTAssertEqual(byPath[userHome + "/Library/Application Support/LarkShell"]?.selfDelta, 0)
        XCTAssertEqual(byPath[userHome + "/Library/Application Support/LarkShell/aha"]?.selfDelta, 0)
        XCTAssertEqual(byPath[userHome + "/Library/Application Support/LarkShell/aha/users"]?.selfDelta, 500_000_000)
    }

    func testComparisonWindowsAndMultiDayGrowthStreak() throws {
        let userHome = "/Users/fixture"
        let scope = [userHome]
        let baseDate = Date()
        func makeSnap(dayOffset: Int, cacheSize: Int64) -> DiskSnapshot {
            let date = Calendar.current.date(byAdding: .day, value: dayOffset, to: baseDate)!
            func d(_ path: String, _ size: Int64) -> UsageEntry {
                UsageEntry(id: "directory:" + path, name: URL(fileURLWithPath: path).lastPathComponent,
                           kind: .directory, size: size, locations: [.init(path: path, size: size, reason: "目录汇总")])
            }
            let entries = [
                d(userHome, cacheSize),
                d(userHome + "/Library", cacheSize),
                d(userHome + "/Library/Caches", cacheSize),
                d(userHome + "/Library/Caches/go-build", cacheSize),
            ]
            return DiskSnapshot(
                date: date,
                totalSize: 500_000_000_000,
                availableSize: 200_000_000_000 - cacheSize,
                topItems: [],
                source: .automatic,
                analysis: UsageAnalysis(version: 1, volumeID: "disk", scope: scope, metric: "allocated-bytes-v3-depth5-same-device", startedAt: date, entries: entries)
            )
        }

        let sMinus6 = makeSnap(dayOffset: -6, cacheSize: 100_000_000)
        let sMinus3 = makeSnap(dayOffset: -3, cacheSize: 100_000_000)
        let sMinus2 = makeSnap(dayOffset: -2, cacheSize: 150_000_000)
        let sMinus1 = makeSnap(dayOffset: -1, cacheSize: 210_000_000)
        let sToday = makeSnap(dayOffset: 0, cacheSize: 300_000_000)
        let history = [sToday, sMinus1, sMinus2, sMinus3, sMinus6]

        let prevReport = SpaceAttributionEngine.makeReport(current: sToday, window: .previousRecord, history: history, installedApplications: [])
        XCTAssertEqual(prevReport.baseline?.id, sMinus1.id)
        XCTAssertEqual(prevReport.culprits.first?.delta, 90_000_000)
        XCTAssertEqual(prevReport.culprits.first?.growthStreak, 3)

        let weekReport = SpaceAttributionEngine.makeReport(current: sToday, window: .days7, history: history, installedApplications: [])
        XCTAssertEqual(weekReport.baseline?.id, sMinus6.id)
        XCTAssertEqual(weekReport.culprits.first?.delta, 200_000_000)

        let customReport = SpaceAttributionEngine.makeReport(current: sToday, window: .custom(sMinus3.id), history: history, installedApplications: [])
        XCTAssertEqual(customReport.baseline?.id, sMinus3.id)
        XCTAssertEqual(customReport.culprits.first?.delta, 200_000_000)
    }

    @MainActor
    func testDeepHotspotMaterializationAndUserCachesSettingPersistence() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("DiskHogHotspot-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let deepBig = root.appendingPathComponent("d1/d2/d3/d4/d5/d6/bigHotspot")
        let deepTiny = root.appendingPathComponent("d1/d2/d3/d4/d5/d6/tinyFolder")
        try FileManager.default.createDirectory(at: deepBig, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: deepTiny, withIntermediateDirectories: true)
        try Data(repeating: 1, count: 4096).write(to: deepBig.appendingPathComponent("payload.bin"))
        try Data(repeating: 1, count: 128).write(to: deepTiny.appendingPathComponent("small.bin"))

        let scanner = DiskScanService(measurement: .logical)
        let report = try await scanner.scanDirectoryWithReport(
            at: root,
            maxDepth: 5,
            hotspotMaxDepth: 8,
            hotspotMinSize: 2048,
            useCache: false
        )
        XCTAssertTrue(report.isComplete)
        XCTAssertEqual(report.item.size, 4096 + 128)

        let analysis = UsageAnalysisService.analyze(
            items: [report.item],
            applications: [],
            home: root,
            scope: [root.standardizedFileURL.path],
            volumeID: "disk",
            startedAt: Date()
        )
        let dirPaths = Set(analysis.entries.filter { $0.kind == .directory }.map { String($0.id.dropFirst("directory:".count)) })
        XCTAssertTrue(dirPaths.contains(deepBig.standardizedFileURL.path), "Large deep hotspot (>= threshold) must be materialized down to depth 8")
        XCTAssertFalse(dirPaths.contains(deepTiny.standardizedFileURL.path), "Tiny deep folder (< threshold) beyond depth 5 must not bloat snapshot")

        // Verify userCaches preference persists across scheduler restarts
        let suite = "DiskHogUserCachesTests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let mockScanner = StorageServiceTests.MockDiskScanService()
        let capture = UsageCaptureService(scanner: mockScanner)
        XCTAssertFalse(capture.includesUserCaches)
        let recorder = SnapshotScheduler(storageService: InMemoryStorageService(), scanService: mockScanner,
                                         captureService: capture, defaults: defaults)
        recorder.setIncludesUserCaches(true)
        XCTAssertTrue(capture.includesUserCaches)
        let secondCapture = UsageCaptureService(scanner: mockScanner)
        let restarted = SnapshotScheduler(storageService: InMemoryStorageService(), scanService: mockScanner,
                                          captureService: secondCapture, defaults: defaults)
        XCTAssertTrue(restarted.includesUserCaches)
        XCTAssertTrue(secondCapture.includesUserCaches)
    }

    func testChangeFilterPrunesDirectoryBranchesAndColumnSortOrdersConsistently() {
        let home = "/Users/tester"
        let t1 = Date(timeIntervalSince1970: 1_760_000_000)
        let t2 = t1.addingTimeInterval(86_400)

        func dir(_ path: String, _ size: Int64) -> UsageEntry {
            UsageEntry(id: "directory:" + path, name: (path as NSString).lastPathComponent, kind: .directory,
                       size: size, locations: [.init(path: path, size: size, reason: "目录汇总")])
        }

        // Day 1 -> Day 2: ~/Library shrinks overall (-10 GB) because OldCache shrank -12 GB,
        // while ~/Library/Application Support/Todesk/dumps grew +2 GB and ~/Static stayed flat.
        let prevEntries = [
            dir(home, 40_000_000_000),
            dir("\(home)/Library", 25_000_000_000),
            dir("\(home)/Library/Caches", 20_000_000_000),
            dir("\(home)/Library/Caches/OldCache", 20_000_000_000),
            dir("\(home)/Library/Application Support", 5_000_000_000),
            dir("\(home)/Library/Application Support/Todesk", 5_000_000_000),
            dir("\(home)/Library/Application Support/Todesk/dumps", 5_000_000_000),
            dir("\(home)/Static", 15_000_000_000)
        ]
        let curEntries = [
            dir(home, 30_000_000_000),
            dir("\(home)/Library", 15_000_000_000),
            dir("\(home)/Library/Caches", 8_000_000_000),
            dir("\(home)/Library/Caches/OldCache", 8_000_000_000),
            dir("\(home)/Library/Application Support", 7_000_000_000),
            dir("\(home)/Library/Application Support/Todesk", 7_000_000_000),
            dir("\(home)/Library/Application Support/Todesk/dumps", 7_000_000_000),
            dir("\(home)/Static", 15_000_000_000)
        ]

        let scope = [home]
        let snap1 = DiskSnapshot(date: t1, totalSize: 500_000_000_000, availableSize: 200_000_000_000, topItems: [], source: .automatic,
                                 analysis: UsageAnalysis(version: 1, volumeID: "v", scope: scope, metric: "allocated-bytes-v3-depth5-same-device", startedAt: t1, entries: prevEntries))
        let snap2 = DiskSnapshot(date: t2, totalSize: 500_000_000_000, availableSize: 210_000_000_000, topItems: [], source: .automatic,
                                 analysis: UsageAnalysis(version: 1, volumeID: "v", scope: scope, metric: "allocated-bytes-v3-depth5-same-device", startedAt: t2, entries: curEntries))

        let report = SpaceAttributionEngine.makeReport(current: snap2, window: .previousRecord, history: [snap1, snap2], installedApplications: [])

        // Increased branch pruning keeps ~/Library -> Application Support -> Todesk -> dumps, drops Static & Caches.
        let increasedRoots = report.filteredTreeRoots(filter: .increased)
        XCTAssertEqual(increasedRoots.map(\.path), [home])
        let homeKidsInc = increasedRoots[0].children
        XCTAssertEqual(homeKidsInc.map(\.path), ["\(home)/Library"])
        XCTAssertEqual(homeKidsInc[0].children.map(\.path), ["\(home)/Library/Application Support"])

        let autoInc = report.autoExpandedAncestors(in: increasedRoots, filter: .increased)
        XCTAssertTrue(autoInc.contains("\(home)/Library/Application Support/Todesk"))
        XCTAssertFalse(autoInc.contains("\(home)/Library/Caches"))

        // Decreased branch pruning keeps Caches/OldCache and drops Todesk & Static.
        let decreasedRoots = report.filteredTreeRoots(filter: .decreased)
        XCTAssertEqual(decreasedRoots[0].children.map(\.path), ["\(home)/Library"])
        XCTAssertEqual(decreasedRoots[0].children[0].children.map(\.path), ["\(home)/Library/Caches"])
        let autoDec = report.autoExpandedAncestors(in: decreasedRoots, filter: .decreased)
        XCTAssertTrue(autoDec.contains("\(home)/Library/Caches"))

        // Culprit filter + column sort consistency
        let incCulprits = report.filteredCulprits(category: nil, filter: .increased, sort: .deltaDescending, search: "")
        XCTAssertEqual(incCulprits.map(\.name), ["Todesk"])
        let decCulprits = report.filteredCulprits(category: nil, filter: .decreased, sort: .deltaAscending, search: "")
        XCTAssertEqual(decCulprits.map(\.name), ["OldCache"])
        let allBySizeAsc = report.filteredCulprits(category: nil, filter: .all, sort: .sizeAscending, search: "")
        XCTAssertEqual(allBySizeAsc.first?.name, "Todesk")
        XCTAssertEqual(allBySizeAsc.last?.name, "Static")
    }

    private func growthSnapshot(_ date: Date, _ sizes: [String: Int64],
                                scope: [String]? = nil, metric: String = "allocated") -> DiskSnapshot {
        let entries = sizes.map { name, size in
            let path = home.path + "/" + name
            return UsageEntry(id: "directory:" + path, name: (path as NSString).lastPathComponent,
                              kind: .directory, size: size, locations: [.init(path: path, size: size, reason: "目录汇总")])
        }.sorted { $0.id < $1.id }
        return DiskSnapshot(date: date, totalSize: 100_000_000_000, availableSize: 40_000_000_000,
                            topItems: [], source: .automatic,
                            analysis: UsageAnalysis(version: 1, volumeID: "disk", scope: scope ?? [home.path],
                                                    metric: metric, startedAt: date, entries: entries))
    }

    @MainActor
    func testPinnedManualComparisonSurvivesReplacementAndKeepsDailyHistorySeparate() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storage = try StorageService(appSupportDirectory: directory)
        let start = Calendar.current.startOfDay(for: Date()).addingTimeInterval(12 * 3600)
        let yesterday = growthSnapshot(start.addingTimeInterval(-86_400), ["Build": 10])
        let today = growthSnapshot(start.addingTimeInterval(-600), ["Build": 20])
        var before = growthSnapshot(start, ["Build": 100, "Removed": 40])
        before.source = .manual
        for snapshot in [yesterday, today, before] { try storage.saveSnapshot(snapshot) }
        let coordinator = SpaceInsightsCoordinator(defaults: nil)
        coordinator.window = .days7
        func refresh() async throws -> SpaceInsightsReport {
            let history = try await storage.loadHistory()
            coordinator.update(current: history.first, history: history, storage: storage)
            for _ in 0..<300 where coordinator.isComputing { try await Task.sleep(nanoseconds: 10_000_000) }
            XCTAssertFalse(coordinator.isComputing)
            return try XCTUnwrap(coordinator.report)
        }
        let initial = try await refresh()
        XCTAssertEqual(initial.baseline?.id, yesterday.id)
        await coordinator.pinCurrent(storage: storage)
        XCTAssertEqual(coordinator.window, .pinned)
        let waiting = try await refresh()
        XCTAssertNil(waiting.baseline)
        XCTAssertNil(waiting.scannedNetDelta)

        var after = growthSnapshot(start.addingTimeInterval(600), ["Build": 250, "Added": 20])
        after.source = .manual
        try storage.saveSnapshot(after)
        let report = try await refresh()
        XCTAssertEqual(report.baseline?.id, before.id)
        XCTAssertEqual(report.comparableSnapshots.map(\.id), [yesterday.id])
        XCTAssertEqual(report.scannedNetDelta, 130)
        let build = try XCTUnwrap(report.culprits.first { $0.name == "Build" })
        XCTAssertEqual(build.delta, 150)
        XCTAssertEqual(report.historyPoints(for: build).map(\.1), [100, 250])
        XCTAssertNil(report.dailyChange(for: build))
        XCTAssertEqual(report.allDirectoryNodes.first { $0.name == "Added" }?.totalDelta, 20)
        XCTAssertEqual(report.allDirectoryNodes.first { $0.name == "Removed" }?.totalDelta, -40)
        let csv = String(decoding: GrowthCSV.data(report: report, rows: [build], timeZone: .gmt), as: UTF8.self)
        XCTAssertTrue(csv.contains(",250,100,150,"))
        XCTAssertTrue(csv.contains(ISO8601DateFormatter().string(from: before.date)))
        XCTAssertEqual(try storage.loadSnapshots().map(\.id), [after.id, today.id, yesterday.id])

        coordinator.window = .days7
        let normal = try await refresh()
        XCTAssertEqual(normal.baseline?.id, yesterday.id)
        coordinator.window = .pinned
        let resumed = try await refresh()
        XCTAssertEqual(resumed.baseline?.id, before.id)
        coordinator.clearPin()
        XCTAssertNil(coordinator.pinnedSnapshot)
        XCTAssertEqual(coordinator.window, .days7)
        let restored = try await refresh()
        XCTAssertEqual(restored.baseline?.id, yesterday.id)
    }

    func testPinNeverFallsBackToAnotherDayForIncompatibleOrOutOfOrderRecords() {
        let date = Date(timeIntervalSince1970: 1_760_000_000)
        let current = growthSnapshot(date, ["Build": 50])
        let earlier = date.addingTimeInterval(-60)
        let automatic = growthSnapshot(date.addingTimeInterval(-86_400), ["Build": 5])
        let history = [automatic, current]
        let valid = growthSnapshot(earlier, ["Build": 20])
        XCTAssertEqual(ComparisonWindow.resolveBaseline(for: current, window: .pinned,
                                                        history: history, pinned: valid)?.id, valid.id)
        let otherVolume = DiskSnapshot(date: earlier, totalSize: 100, availableSize: 50, topItems: [],
            analysis: UsageAnalysis(version: 1, volumeID: "external", scope: [home.path], metric: "allocated",
                                    startedAt: earlier, entries: []))
        let invalid: [DiskSnapshot?] = [nil, current, valid.summarized(), otherVolume,
            growthSnapshot(earlier, ["Build": 10], metric: "logical"),
            growthSnapshot(earlier, ["Build": 10], scope: [home.path, "/Applications"]),
            growthSnapshot(date, ["Build": 10]), growthSnapshot(date.addingTimeInterval(10), ["Build": 10])]
        for pinned in invalid {
            XCTAssertNil(ComparisonWindow.resolveBaseline(for: current, window: .pinned,
                                                          history: history, pinned: pinned))
        }
    }

    @MainActor
    func testPinRequiresReadableDetailsAndIsReleasedOnWindowClose() async throws {
        let storage = InMemoryStorageService()
        let coordinator = SpaceInsightsCoordinator(defaults: nil)
        let current = growthSnapshot(Date(), ["Build": 5])
        coordinator.update(current: current, history: [current], storage: storage)
        await coordinator.pinCurrent(storage: storage)
        XCTAssertNotNil(coordinator.comparisonError)
        XCTAssertNil(coordinator.pinnedSnapshot)
        try storage.saveSnapshot(current)
        await coordinator.pinCurrent(storage: storage)
        XCTAssertNil(coordinator.comparisonError)
        XCTAssertEqual(coordinator.pinnedSnapshot?.id, current.id)
        coordinator.update(current: current, history: [current], storage: storage)
        XCTAssertEqual(coordinator.report?.window, .pinned)
        coordinator.setWindowOpen(false)
        XCTAssertNil(coordinator.pinnedSnapshot)
        XCTAssertNil(coordinator.report)
        coordinator.setWindowOpen(true, current: current, history: [current], storage: storage)
        XCTAssertEqual(coordinator.report?.window, .previousRecord)
    }

    @MainActor
    func testMissingCurrentDetailDoesNotReportAllPinnedFilesAsRemoved() async throws {
        let storage = InMemoryStorageService()
        let coordinator = SpaceInsightsCoordinator(defaults: nil)
        let before = growthSnapshot(Date().addingTimeInterval(-60), ["Build": 50])
        try storage.saveSnapshot(before)
        coordinator.update(current: before, history: [before], storage: storage)
        await coordinator.pinCurrent(storage: storage)
        var after = growthSnapshot(Date(), ["Build": 80])
        after.source = .manual
        let summary = after.summarized()
        coordinator.update(current: summary, history: [summary, before], storage: storage)
        for _ in 0..<300 where coordinator.isComputing { try await Task.sleep(nanoseconds: 10_000_000) }
        XCTAssertNil(coordinator.report)
        XCTAssertNotNil(coordinator.comparisonError)
        XCTAssertEqual(coordinator.pinnedSnapshot?.id, before.id)
        try storage.saveSnapshot(after)
        coordinator.update(current: summary, history: [summary, before], storage: storage)
        for _ in 0..<300 where coordinator.isComputing { try await Task.sleep(nanoseconds: 10_000_000) }
        XCTAssertNil(coordinator.comparisonError)
        XCTAssertEqual(coordinator.report?.scannedNetDelta, 30)
    }

    func testRecentPatternsUseActualRangeAndSingleIntervalShare() throws {
        let mib: Int64 = 1024 * 1024
        let date = Date(timeIntervalSince1970: 1_760_000_000)
        func trend(_ values: [Int64?]) -> RecentGrowth? {
            let dates = values.indices.map { date.addingTimeInterval(Double($0) * 86_400) }
            return RecentGrowth(dates: dates[...], sizes: values.map { $0.map { $0 * mib } })
        }
        XCTAssertNil(trend([1, 100, 100]))
        XCTAssertNil(trend([1, 100, nil, 200, 200, 200]))
        XCTAssertEqual(trend([10, 15, 20, 25])?.pattern, .growing)
        XCTAssertEqual(trend([25, 20, 15, 10])?.pattern, .shrinking)
        XCTAssertEqual(trend([10, 12, 9, 13])?.pattern, .stable)
        XCTAssertEqual(trend([10, 13, 16, 19])?.pattern, .fluctuating)
        XCTAssertEqual(trend([10, 100, 5, 10])?.pattern, .fluctuating)
        XCTAssertEqual(trend([10, 10, 59, 59])?.pattern, .fluctuating)
        XCTAssertEqual(trend([0, 15, 84, 100])?.pattern, .growing)
        let spike = try XCTUnwrap(trend([nil, 0, 15, 85, 100]))
        XCTAssertEqual(spike.pattern, .spike)
        XCTAssertEqual(spike.sampleCount, 4)
        XCTAssertEqual(spike.netChange, 100 * mib)
        XCTAssertEqual(spike.peakChange, 70 * mib)
        XCTAssertEqual(spike.peakStart, date.addingTimeInterval(2 * 86_400))
        XCTAssertEqual(spike.peakEnd, date.addingTimeInterval(3 * 86_400))
    }

    func testSpikeFilterUsesRecentHistoryEvenWhenSelectedPeriodIsFlat() throws {
        let date = Date(timeIntervalSince1970: 1_760_000_000)
        func sample(_ day: Int) -> DiskSnapshot {
            growthSnapshot(date.addingTimeInterval(Double(day) * 86_400), [
                "Build": day >= 8 ? 900_000_000 : 100_000_000,
                "Other": Int64(day + 1) * 100_000_000
            ])
        }
        let history = (0...9).map(sample)
        let today = sample(10)
        for window in [ComparisonWindow.previousRecord, .days7, .custom(history[0].id)] {
            let report = SpaceAttributionEngine.makeReport(current: today, window: window,
                                                           history: history.reversed(), installedApplications: [])
            let rows = report.filteredCulprits(category: .workspace, filter: .spike,
                                               sort: .deltaDescending, search: "bui")
            XCTAssertEqual(rows.map(\.name), ["Build"])
            let build = try XCTUnwrap(rows.first)
            XCTAssertEqual(build.recentGrowth?.sampleCount, 7)
            XCTAssertEqual(build.recentGrowth?.peakStart, history[7].date)
            XCTAssertEqual(build.recentGrowth?.peakEnd, history[8].date)
            XCTAssertEqual(build.delta, window == .previousRecord ? 0 : 800_000_000)
            XCTAssertEqual(report.culprits.first { $0.name == "Other" }?.recentGrowth?.pattern, .growing)
            XCTAssertTrue(report.filteredCulprits(category: nil, filter: .spike,
                                                  sort: .sizeDescending, search: "Other").isEmpty)
        }
        var manual = history[8]
        manual.source = .manual
        let broken = SpaceAttributionEngine.makeReport(current: today, window: .previousRecord,
            history: Array(history.prefix(8)) + [manual, history[9]], installedApplications: [])
        XCTAssertTrue(broken.culprits.allSatisfy { $0.recentGrowth == nil })
    }

    func testUnavailableShallowHistoryCannotManufactureSpikesOrStreaks() throws {
        let date = Date(timeIntervalSince1970: 1_760_000_000)
        let key = "directory:" + home.path + "/Build"
        let records = (0...3).map { day in
            growthSnapshot(date.addingTimeInterval(Double(day) * 86_400),
                           ["Build": day >= 2 ? 1_000_000_000 : 10_000_000])
        }
        let summaries = records.dropLast().map { $0.summarized() }
        var sizes = Dictionary(uniqueKeysWithValues: records.dropLast().map {
            ($0.id, StorageService.extractShallowEntrySizes(from: $0))
        })
        func report() -> SpaceInsightsReport {
            SpaceAttributionEngine.makeReport(current: records[3], baseline: records[2], window: .previousRecord,
                comparableSnapshots: summaries, shallowHistorySizes: sizes, installedApplications: [])
        }
        XCTAssertEqual(report().culprits.first?.recentGrowth?.pattern, .spike)
        sizes[records[1].id] = nil
        let missing = report()
        let row = try XCTUnwrap(missing.culprits.first)
        XCTAssertNil(row.recentGrowth)
        XCTAssertEqual(missing.historyPoints(for: row).map(\.1), [10_000_000, 1_000_000_000, 1_000_000_000])
        sizes[records[1].id] = [key: 0]
        XCTAssertEqual(report().culprits.first?.recentGrowth?.pattern, .spike)
        sizes[records[2].id] = nil
        XCTAssertEqual(report().culprits.first?.growthStreak, 0)
    }

    func testGrowthRateAndDailyChangeFollowSelectedAggregateBaseline() throws {
        let date = Date(timeIntervalSince1970: 1_760_000_000)
        let cache = "Library/Caches/" + app.bundleID
        let container = "Library/Containers/" + app.bundleID
        let earlier = growthSnapshot(date.addingTimeInterval(-4 * 86_400),
                                     [cache: 20_000_000, container: 80_000_000, "Large": 10_000_000_000])
        let previous = growthSnapshot(date.addingTimeInterval(-36 * 3600),
                                      [cache: 25_000_000, container: 25_000_000, "Large": 11_000_000_000])
        let current = growthSnapshot(date, [cache: 100_000_000, container: 100_000_000, "Large": 11_000_000_000])
        let history = [earlier, previous, current]
        let week = SpaceAttributionEngine.makeReport(current: current, window: .days7, history: history, installedApplications: [app])
        let editor = try XCTUnwrap(week.culprits.first { $0.name == app.name })
        XCTAssertEqual(editor.locations.count, 2)
        XCTAssertEqual(editor.growthRate, .ratio(1))
        XCTAssertEqual(week.dailyChange(for: editor), 25_000_000)
        XCTAssertEqual(week.filteredCulprits(category: nil, filter: .increased, sort: .deltaDescending, search: "").first?.name, "Large")
        XCTAssertEqual(week.filteredCulprits(category: nil, filter: .increased, overviewSort: .growthRateDescending, search: "").first?.name, app.name)

        let recent = SpaceAttributionEngine.makeReport(current: current, window: .custom(previous.id), history: history, installedApplications: [app])
        let match = try XCTUnwrap(recent.filteredCulprits(category: .application, filter: .increased,
                                                          overviewSort: .growthRateDescending, search: "eDiT").first)
        XCTAssertEqual(match.growthRate, .ratio(3))
        XCTAssertEqual(recent.dailyChange(for: match), 100_000_000)
    }

    func testGrowthRateSortUsesRawSignedRatesThenNewAndUnavailableInBothDirections() throws {
        let date = Date(timeIntervalSince1970: 1_760_000_000)
        // Small and Larger have the same rate. Near has a lower rate that displays identically.
        let previous = growthSnapshot(date.addingTimeInterval(-86_400),
                                      ["Small": 100, "Larger": 200, "Twin": 200, "Near": 999_999,
                                       "Removed": 50, "Shrink": 80, "Flat": 10, "Empty": 0])
        let current = growthSnapshot(date, ["Small": 200, "Larger": 400, "Twin": 400, "Near": 1_999_997,
                                            "Shrink": 40, "Flat": 10, "Empty": 0, "New": 10])
        let report = SpaceAttributionEngine.makeReport(current: current, window: .previousRecord, history: [previous], installedApplications: [])
        func names(_ sort: OverviewColumnSort) -> [String] {
            report.filteredCulprits(category: nil, filter: .all, overviewSort: sort, search: "").map(\.name)
        }
        XCTAssertEqual(names(.growthRateDescending), ["Larger", "Twin", "Small", "Near", "Flat", "Shrink", "Removed", "New", "Empty"])
        XCTAssertEqual(names(.growthRateAscending), ["Removed", "Shrink", "Flat", "Near", "Larger", "Twin", "Small", "New", "Empty"])
        let expected: [(String, CulpritGrowthRate, Double)] = [
            ("New", .new, 10), ("Removed", .ratio(-1), -50), ("Shrink", .ratio(-0.5), -40),
            ("Empty", .unavailable, 0), ("Flat", .ratio(0), 0)
        ]
        for (name, rate, daily) in expected {
            let culprit = try XCTUnwrap(report.culprits.first { $0.name == name })
            XCTAssertEqual(culprit.growthRate, rate)
            XCTAssertEqual(report.dailyChange(for: culprit), daily)
        }
    }

    func testGrowthMetricsRequireComparableSizesAndPositiveElapsedTime() throws {
        let date = Date(timeIntervalSince1970: 1_760_000_000)
        let earlier = date.addingTimeInterval(-86_400)
        let sizes: [String: Int64] = ["One": 10, "Two": 100]
        let current = growthSnapshot(date, sizes)
        let history = [growthSnapshot(earlier, sizes, scope: [home.path, "/Applications"]),
                       growthSnapshot(earlier, sizes, metric: "logical")]
        let report = SpaceAttributionEngine.makeReport(current: current, window: .previousRecord, history: history, installedApplications: [])
        XCTAssertNil(report.baseline)
        let sorted = report.filteredCulprits(category: nil, filter: .increased, overviewSort: .growthRateAscending, search: "")
        XCTAssertEqual(sorted.map(\.name), ["Two", "One"])
        for culprit in sorted {
            XCTAssertEqual(culprit.growthRate, .unavailable)
            XCTAssertNil(report.dailyChange(for: culprit))
        }

        func comparing(to baselineDate: Date) -> SpaceInsightsReport {
            SpaceAttributionEngine.makeReport(current: current, baseline: growthSnapshot(baselineDate, sizes),
                                              window: .previousRecord, comparableSnapshots: [], installedApplications: [])
        }
        for invalid in [date, date.addingTimeInterval(1)] {
            let invalidReport = comparing(to: invalid)
            let culprit = try XCTUnwrap(invalidReport.culprits.first)
            XCTAssertNil(invalidReport.dailyChange(for: culprit))
        }
        let location = SpaceCulpritLocation(path: "/deep", currentSize: 20, previousSize: nil,
                                            reason: "", hotspotPath: "/deep", hotspotDelta: nil)
        let incomplete = SpaceCulprit(id: "deep", name: "Deep", category: .workspace, bundleID: nil, appBundlePath: nil,
                                      currentSize: 20, previousSize: 20, growthStreak: 0, primaryHotspotPath: "/deep",
                                      primaryHotspotDelta: nil, locations: [location])
        XCTAssertEqual(incomplete.growthRate, .unavailable)
        XCTAssertNil(comparing(to: earlier).dailyChange(for: incomplete))
    }

    func testGrowthRateRanksAllMatchesBeforeDisplayLimitAndTakesPriorityOverStreak() {
        let date = Date(timeIntervalSince1970: 1_760_000_000)
        let names = (0..<120).map { "Large\($0)" }
        func sample(_ daysAgo: Int, large: Int64, small: Int64) -> DiskSnapshot {
            var sizes = Dictionary(uniqueKeysWithValues: names.map { ($0, large) })
            sizes["Small"] = small
            return growthSnapshot(date.addingTimeInterval(-Double(daysAgo) * 86_400), sizes)
        }
        let current = sample(0, large: 130_000_000, small: 30_000_000)
        let history = [sample(3, large: 100_000_000, small: 10_000_000),
                       sample(2, large: 110_000_000, small: 10_000_000),
                       sample(1, large: 120_000_000, small: 20_000_000)]
        let report = SpaceAttributionEngine.makeReport(current: current, window: .previousRecord, history: history, installedApplications: [])
        let byStreak = report.filteredCulprits(category: nil, filter: .streak, sort: .deltaDescending, search: "")
        XCTAssertEqual(byStreak.count, 121)
        XCTAssertEqual(byStreak.first?.growthStreak, 3)
        XCTAssertEqual(byStreak.last?.name, "Small")
        let byRate = report.filteredCulprits(category: nil, filter: .streak, overviewSort: .growthRateDescending, search: "")
        XCTAssertEqual(byRate.prefix(120).first?.name, "Small")
        XCTAssertEqual(byRate.first?.growthStreak, 2)
    }

    func testCompactDirectoryUsageEntryRoundTripsAndDecodesLegacyVerboseJSON() throws {
        let path = "/Users/fixture/Library/Caches/go-build"
        let directoryEntry = UsageEntry(
            id: "directory:" + path,
            name: "go-build",
            kind: .directory,
            size: 4_096,
            locations: [.init(path: path, size: 4_096, reason: "目录汇总")]
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let encodedData = try encoder.encode(directoryEntry)
        let encodedObject = try XCTUnwrap(JSONSerialization.jsonObject(with: encodedData) as? [String: Any])
        XCTAssertNil(encodedObject["locations"])
        XCTAssertNil(encodedObject["name"])

        let roundTripped = try JSONDecoder().decode(UsageEntry.self, from: encodedData)
        XCTAssertEqual(roundTripped, directoryEntry)
        XCTAssertEqual(roundTripped.name, "go-build")
        XCTAssertEqual(roundTripped.directoryPath, path)
        XCTAssertEqual(roundTripped.locations, [.init(path: path, size: 4_096, reason: "目录汇总")])

        let legacyJSON = """
        {"id":"directory:/Users/fixture/Library/Caches/go-build","kind":"directory","locations":[{"path":"/Users/fixture/Library/Caches/go-build","reason":"目录汇总","size":4096}],"name":"go-build","size":4096}
        """
        let decodedLegacy = try JSONDecoder().decode(UsageEntry.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decodedLegacy, directoryEntry)
        XCTAssertGreaterThan(legacyJSON.utf8.count, encodedData.count)
    }

    @MainActor
    func testSummaryHistoryHydratesInsightsStreaksAndReleasesMemoryWhenWindowCloses() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DiskHogSummaryHistory-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let cacheRoot = FileManager.default.temporaryDirectory.appendingPathComponent("DiskHogIndexCache-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: cacheRoot) }
        let cacheFile = cacheRoot.appendingPathComponent("snapshot-index-v1.json")
        let storage = try StorageService(appSupportDirectory: directory, indexCacheURL: cacheFile)
        let userHome = "/Users/fixture"
        let scope = [userHome]
        let baseDate = Date()

        func buildSnapshot(dayOffset: Int, cacheSize: Int64) -> DiskSnapshot {
            let snapshotDate = Calendar.current.date(byAdding: .day, value: dayOffset, to: baseDate)!
            func makeDir(_ dirPath: String, _ dirSize: Int64) -> UsageEntry {
                UsageEntry(
                    id: "directory:" + dirPath,
                    name: URL(fileURLWithPath: dirPath).lastPathComponent,
                    kind: .directory,
                    size: dirSize,
                    locations: [.init(path: dirPath, size: dirSize, reason: "目录汇总")]
                )
            }
            let entries = [
                makeDir(userHome, cacheSize),
                makeDir(userHome + "/Library", cacheSize),
                makeDir(userHome + "/Library/Caches", cacheSize),
                makeDir(userHome + "/Library/Caches/go-build", cacheSize),
                makeDir(userHome + "/Library/Caches/go-build/00/shard", cacheSize)
            ]
            return DiskSnapshot(
                date: snapshotDate,
                totalSize: 500_000_000_000,
                availableSize: 200_000_000_000 - cacheSize,
                topItems: [],
                source: .automatic,
                analysis: UsageAnalysis(
                    version: 1,
                    volumeID: "disk",
                    scope: scope,
                    metric: "allocated-bytes-v3-depth5-same-device",
                    startedAt: snapshotDate,
                    entries: entries
                )
            )
        }

        let dayMinus3 = buildSnapshot(dayOffset: -3, cacheSize: 100_000_000)
        let dayMinus2 = buildSnapshot(dayOffset: -2, cacheSize: 130_000_000)
        let dayMinus1 = buildSnapshot(dayOffset: -1, cacheSize: 170_000_000)
        let today = buildSnapshot(dayOffset: 0, cacheSize: 230_000_000)
        for record in [dayMinus3, dayMinus2, dayMinus1] {
            try storage.saveSnapshot(record)
        }
        let saveResult = try await storage.saveAndPrune(today, olderThan: 90)
        XCTAssertEqual(saveResult.history.count, 4)
        XCTAssertTrue(saveResult.history.allSatisfy(\.isSummaryOnly))
        XCTAssertTrue(saveResult.history.allSatisfy { $0.analysis?.entries.isEmpty == true })
        XCTAssertTrue(FileManager.default.fileExists(atPath: cacheFile.path))

        let restartedStorage = try StorageService(appSupportDirectory: directory, indexCacheURL: cacheFile)
        let loadedHistory = try await restartedStorage.loadHistory()
        XCTAssertEqual(loadedHistory.count, 4)
        XCTAssertTrue(loadedHistory.allSatisfy(\.isSummaryOnly))

        let suiteName = "DiskHogCoordinatorTests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let coordinator = SpaceInsightsCoordinator(defaults: defaults)
        coordinator.update(current: loadedHistory.first, history: loadedHistory, storage: restartedStorage)
        for _ in 0..<100 where coordinator.report == nil {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        let hydratedReport = try XCTUnwrap(coordinator.report)
        XCTAssertTrue(hydratedReport.current.isSummaryOnly)
        XCTAssertTrue(hydratedReport.current.analysis?.entries.isEmpty == true)
        let culprit = try XCTUnwrap(hydratedReport.culprits.first)
        XCTAssertEqual(culprit.delta, 60_000_000)
        XCTAssertEqual(culprit.growthStreak, 3)
        XCTAssertEqual(hydratedReport.historyPoints(for: culprit).map(\.1), [100_000_000, 130_000_000, 170_000_000, 230_000_000])
        XCTAssertEqual(culprit.recentGrowth?.pattern, .growing)
        XCTAssertEqual(hydratedReport.directoryNodeCount, 6)
        XCTAssertEqual(hydratedReport.allDirectoryNodes.count, 6)

        coordinator.setWindowOpen(false)
        XCTAssertNil(coordinator.report)

        coordinator.setWindowOpen(true, current: loadedHistory.first, history: loadedHistory, storage: restartedStorage)
        for _ in 0..<100 where coordinator.report == nil {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertEqual(coordinator.report?.culprits.first?.delta, 60_000_000)
    }

    @MainActor
    func testCaptureReleasesRawFileTreeAndPreservesPreferencePlistAttribution() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("DiskHogNoTreeLeak-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let userDir = root.appendingPathComponent("User")
        let appsDir = root.appendingPathComponent("Applications")
        let appContents = appsDir.appendingPathComponent("Editor.app/Contents")
        let prefsDir = userDir.appendingPathComponent("Library/Preferences")
        let docsDir = userDir.appendingPathComponent("Documents")
        for folder in [appContents, prefsDir, docsDir] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        let infoPlist: [String: Any] = [
            "CFBundleIdentifier": "com.example.Editor",
            "CFBundleName": "Editor",
            "CFBundlePackageType": "APPL"
        ]
        let plistData = try PropertyListSerialization.data(fromPropertyList: infoPlist, format: .xml, options: 0)
        try plistData.write(to: appContents.appendingPathComponent("Info.plist"))
        try Data(repeating: 3, count: 4096).write(to: prefsDir.appendingPathComponent("com.example.Editor.plist"))
        try Data(repeating: 5, count: 8192).write(to: docsDir.appendingPathComponent("notes.txt"))

        let scanner = DiskScanService(homeDirectory: userDir, measurement: .logical)
        let storage = try StorageService(appSupportDirectory: root.appendingPathComponent("History"))
        let capture = UsageCaptureService(scanner: scanner, home: userDir, roots: [userDir, appsDir])
        let scheduler = SnapshotScheduler(
            storageService: storage,
            scanService: scanner,
            permissionManager: StorageServiceTests.MockPermissionManager(),
            captureService: capture
        )
        defer { scheduler.stop() }
        scheduler.start(createImmediately: true)
        await scheduler.snapshotTask?.value

        XCTAssertTrue(scheduler.latestItems.isEmpty)
        XCTAssertEqual(scheduler.history.count, 1)
        XCTAssertTrue(scheduler.history.first?.isSummaryOnly == true)

        let fullSnapshot = try XCTUnwrap(storage.loadSnapshots().first)
        let appEntry = try XCTUnwrap(fullSnapshot.analysis?.entries.first { $0.id == "application:com.example.Editor" })
        XCTAssertTrue(appEntry.locations.contains { $0.path.hasSuffix("com.example.Editor.plist") })
        let docsEntry = try XCTUnwrap(fullSnapshot.analysis?.entries.first { $0.id.hasSuffix("/Documents") })
        XCTAssertEqual(docsEntry.size, 8192)
    }

    @MainActor
    func testDefaultCaptureOrdersSmallerRootsBeforeHomeWhilePreservingSortedScope() {
        let scanner = StorageServiceTests.MockDiskScanService()
        let capture = UsageCaptureService(scanner: scanner)

        XCTAssertEqual(capture.roots.map(\.path), ["/Applications", capture.home.path])

        capture.includesSharedLibrary = true
        XCTAssertEqual(capture.roots.map(\.path), ["/Library", "/Applications", capture.home.path])

        capture.includesUserCaches = true
        let cachePaths = UsageCaptureService.darwinUserCacheRoots().map(\.path)
        XCTAssertEqual(capture.roots.map(\.path), cachePaths + ["/Library", "/Applications", capture.home.path])
    }

    @MainActor
    func testAutomaticFailuresBackOffExponentiallyCapForTodayAndResetOnManualOrNewDay() async throws {
        var currentDate = Calendar.current.startOfDay(for: Date()).addingTimeInterval(3600)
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
            now: { currentDate }
        )
        defer { scheduler.stop() }

        // Failure 1 -> 15m backoff
        scheduler.start(createImmediately: true)
        await scheduler.snapshotTask?.value
        XCTAssertEqual(scanner.scanCalls, 1)
        XCTAssertEqual(scheduler.status, "未完成记录 · 15 分钟后重试")
        XCTAssertEqual(scheduler.compactMenuStatus, "记录未完成")
        XCTAssertEqual(scheduler.menuErrorGuidance, "打开空间分析查看原因 · 15 分钟后重试")

        currentDate = currentDate.addingTimeInterval(14 * 60)
        scheduler.checkNow()
        XCTAssertNil(scheduler.snapshotTask)

        // Failure 2 -> 1h backoff
        currentDate = currentDate.addingTimeInterval(2 * 60)
        scheduler.checkNow()
        await scheduler.snapshotTask?.value
        XCTAssertEqual(scanner.scanCalls, 2)
        XCTAssertEqual(scheduler.status, "未完成记录 · 1 小时后重试")

        currentDate = currentDate.addingTimeInterval(59 * 60)
        scheduler.checkNow()
        XCTAssertNil(scheduler.snapshotTask)

        // Failure 3 -> 4h backoff
        currentDate = currentDate.addingTimeInterval(2 * 60)
        scheduler.checkNow()
        await scheduler.snapshotTask?.value
        XCTAssertEqual(scanner.scanCalls, 3)
        XCTAssertEqual(scheduler.status, "未完成记录 · 4 小时后重试")

        currentDate = currentDate.addingTimeInterval(3 * 3600 + 59 * 60)
        scheduler.checkNow()
        XCTAssertNil(scheduler.snapshotTask)

        // Failure 4 -> automatic retries paused for rest of calendar day
        currentDate = currentDate.addingTimeInterval(2 * 60)
        scheduler.checkNow()
        await scheduler.snapshotTask?.value
        XCTAssertEqual(scanner.scanCalls, 4)
        XCTAssertEqual(scheduler.status, "未完成记录 · 今日暂停自动重试")
        XCTAssertEqual(scheduler.menuErrorGuidance, "打开空间分析查看原因 · 今日暂停自动重试")

        currentDate = currentDate.addingTimeInterval(10 * 3600)
        scheduler.checkNow()
        XCTAssertNil(scheduler.snapshotTask, "Exhausted daily retries must not thrash in the background")

        // Explicit manual scan still runs immediately while automatic retries are paused.
        scheduler.scanNow()
        await scheduler.snapshotTask?.value
        XCTAssertEqual(scanner.scanCalls, 5)

        // Day rollover clears the daily retry cap and records the new day's baseline.
        scanner.scannedReports.removeAll()
        scanner.scannedItems[root] = .success(item(root.path, size: 80))
        currentDate = Calendar.current.date(byAdding: .day, value: 1, to: currentDate)!
        scheduler.checkNow()
        await scheduler.snapshotTask?.value
        XCTAssertEqual(scanner.scanCalls, 6)
        XCTAssertEqual(scheduler.status, "今日已记录")
        XCTAssertNil(scheduler.errorMessage)
        XCTAssertEqual(try storage.loadSnapshots().count, 1)
    }

    @MainActor
    func testMenuCompactStatusAndChineseTimestampsAvoidTruncationAndLocaleMixing() {
        let scanner = StorageServiceTests.MockDiskScanService()
        let scheduler = SnapshotScheduler(storageService: InMemoryStorageService(), scanService: scanner)
        XCTAssertEqual(scheduler.compactMenuStatus, "等待每日记录")

        scheduler.setAutomaticEnabled(false)
        XCTAssertEqual(scheduler.compactMenuStatus, "已暂停")
        XCTAssertEqual(scheduler.menuStatusTooltip, "自动记录已暂停")

        scheduler.setAutomaticEnabled(true)
        scheduler.setIncludesUserCaches(true)
        XCTAssertEqual(scheduler.status, "扫描范围已更新，请点击“扫描”")
        XCTAssertEqual(scheduler.compactMenuStatus, "范围已更新")

        let sampleDate = Date(timeIntervalSince1970: 1_765_800_000)
        let formatted = growthTimestamp(sampleDate)
        XCTAssertTrue(formatted.contains("年") && formatted.contains("月") && formatted.contains("日"))
        XCTAssertFalse(formatted.contains(" at "))
    }

}
