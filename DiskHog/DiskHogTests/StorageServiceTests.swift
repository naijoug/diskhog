//
//  StorageServiceTests.swift
//  DiskHogTests
//
//  Created on 2025-11-18.
//

import XCTest
@testable import DiskHog

final class StorageServiceTests: XCTestCase {
    @MainActor
    func testBackgroundSaveLoadsHistoryOnceAndPreservesBaselineAndManualRecords() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let manager = BackgroundStorageFileManager()
        let storage = try StorageService(appSupportDirectory: directory, fileManager: manager)
        let old = DiskSnapshot(date: Date().addingTimeInterval(-100 * 86400), totalSize: 100, availableSize: 20, topItems: [], source: .automatic)
        let baseline = DiskSnapshot(date: Date(), totalSize: 100, availableSize: 30, topItems: [], source: .automatic)
        let replacement = DiskSnapshot(date: Date(), totalSize: 100, availableSize: 40, topItems: [], source: .automatic)
        let manual = DiskSnapshot(date: Date(), totalSize: 100, availableSize: 50, topItems: [], source: .manual)
        _ = try await storage.saveAndPrune(old, olderThan: 0)
        let before = manager.listCount
        let saved = try await storage.saveAndPrune(baseline, olderThan: 90)
        XCTAssertEqual(manager.listCount - before, 1, "Saving and retention must share one history load")
        XCTAssertEqual(saved.history.map(\.id), [baseline.id])
        XCTAssertNil(saved.cleanupWarning)
        async let first = storage.saveAndPrune(replacement, olderThan: 90)
        async let second = storage.saveAndPrune(manual, olderThan: 90)
        _ = try await (first, second)
        let loaded = try await storage.loadHistory()
        XCTAssertEqual(Set(loaded.map(\.id)), Set([baseline.id, manual.id]))
    }

    @MainActor
    func testCancelledBackgroundSaveDoesNotWriteHistory() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storage = try StorageService(appSupportDirectory: directory)
        let snapshot = DiskSnapshot(date: Date(), totalSize: 100, availableSize: 30, topItems: [], source: .automatic)
        let task = Task { try await storage.saveAndPrune(snapshot, olderThan: 90) }
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("A cancelled save must not write a baseline")
        } catch is CancellationError {}
        let loaded = try await storage.loadHistory()
        XCTAssertTrue(loaded.isEmpty)
    }

    @MainActor
    final class MockDiskScanService: DiskScanning {
        var topLevelDirectories: [URL] = []
        var topLevelItems: [URL]?
        var scannedItems: [URL: Result<DiskItem, Error>] = [:]
        var scannedReports: [URL: Result<DiskScanReport, Error>] = [:]
        private(set) var scannedURLs: [URL] = []
        var scanCalls: Int { scannedURLs.count }
        var suspendScans = false
        var onScanStarted: (() -> Void)?
        private var continuations: [CheckedContinuation<Void, Never>] = []

        func resumeNextScan() {
            guard !continuations.isEmpty else { return }
            continuations.removeFirst().resume()
        }

        func scanDirectory(at url: URL, maxDepth: Int, useCache: Bool) async throws -> DiskItem {
            if let result = scannedItems[url] {
                switch result {
                case .success(let item):
                    return item
                case .failure(let error):
                    throw error
                }
            }

            throw DiskHogError.invalidPath
        }

        func scanDirectoryWithReport(at url: URL, maxDepth: Int, useCache: Bool) async throws -> DiskScanReport {
            scannedURLs.append(url)
            if suspendScans {
                await withCheckedContinuation { continuation in
                    continuations.append(continuation)
                    onScanStarted?()
                }
            }
            if let result = scannedReports[url] {
                switch result {
                case .success(let report):
                    return report
                case .failure(let error):
                    throw error
                }
            }

            let item = try await scanDirectory(at: url, maxDepth: maxDepth, useCache: useCache)
            return DiskScanReport(item: item)
        }

        func clearCache() {}

        func clearCache(for url: URL) {}

        func getTopLevelDirectories() -> [URL] {
            topLevelDirectories
        }

        func getTopLevelItems() -> [URL] {
            topLevelItems ?? topLevelDirectories
        }
    }

    final class MockPermissionManager: PermissionManaging {
        var hasFullDiskAccessValue = true
        var firstLaunchValue = false

        func hasFullDiskAccess() -> Bool {
            hasFullDiskAccessValue
        }

        func isFirstLaunch() -> Bool {
            firstLaunchValue
        }

        func markFirstLaunchCompleted() {
            firstLaunchValue = false
        }
    }

    var sut: StorageService!
    var testDirectory: URL!

    override func setUp() {
        super.setUp()

        // 创建测试用的临时存储目录
        testDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("DiskHogStorageTests_\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: testDirectory, withIntermediateDirectories: true)

        sut = try? StorageService(appSupportDirectory: testDirectory)
    }

    override func tearDown() {
        // 清理测试目录
        if FileManager.default.fileExists(atPath: testDirectory.path) {
            try? FileManager.default.removeItem(at: testDirectory)
        }
        sut = nil
        super.tearDown()
    }

    // MARK: - 测试快照保存

    func testSaveSnapshot_CreatesFile() throws {
        // Given: 一个测试快照
        let snapshot = createTestSnapshot()

        // When: 保存快照
        try sut.saveSnapshot(snapshot)

        // Then: 应该能够加载快照
        let loadedSnapshots = try sut.loadSnapshots()
        XCTAssertTrue(loadedSnapshots.contains { $0.id == snapshot.id })
    }

    func testSaveSnapshot_WithMultipleSnapshots_SavesAll() throws {
        // Given: 多个快照
        let snapshot1 = createTestSnapshot(date: Date())
        let snapshot2 = createTestSnapshot(date: Date().addingTimeInterval(-86400)) // 1天前

        // When: 保存所有快照
        try sut.saveSnapshot(snapshot1)
        try sut.saveSnapshot(snapshot2)

        // Then: 应该能够加载所有快照
        let loadedSnapshots = try sut.loadSnapshots()
        XCTAssertGreaterThanOrEqual(loadedSnapshots.count, 2)
    }

    // MARK: - 测试快照加载

    func testLoadSnapshots_WithNoSnapshots_ReturnsEmptyArray() throws {
        // Given: 隔离的临时目录中没有保存任何快照

        // When: 加载快照
        let result = try sut.loadSnapshots()

        // Then: 应该返回空数组
        XCTAssertTrue(result.isEmpty)
    }

    func testStorageInitialization_WithFileAtDirectoryPath_Throws() throws {
        let fileURL = testDirectory.appendingPathComponent("not-a-directory")
        try Data("fixture".utf8).write(to: fileURL)
        XCTAssertThrowsError(try StorageService(appSupportDirectory: fileURL))
    }

    func testLoadSnapshots_WhenAllFilesAreInvalid_ReportsError() throws {
        try Data("invalid JSON".utf8).write(to: testDirectory.appendingPathComponent("snapshot_invalid.json"))
        XCTAssertThrowsError(try sut.loadSnapshots())
    }

    func testLoadSnapshots_SkipsInvalidFilesWhenReadableHistoryExists() throws {
        let valid = createTestSnapshot()
        try sut.saveSnapshot(valid)
        try Data("invalid JSON".utf8).write(to: testDirectory.appendingPathComponent("snapshot_invalid.json"))
        XCTAssertEqual(try sut.loadSnapshots().map(\.id), [valid.id])
    }

    func testLoadSnapshots_ReturnsSortedByDate() throws {
        // Given: 多个不同日期的快照
        let date1 = Date()
        let date2 = date1.addingTimeInterval(-86400) // 1天前
        let date3 = date1.addingTimeInterval(-172800) // 2天前

        let snapshot1 = createTestSnapshot(date: date1)
        let snapshot2 = createTestSnapshot(date: date2)
        let snapshot3 = createTestSnapshot(date: date3)

        // When: 保存并加载
        try sut.saveSnapshot(snapshot3)
        try sut.saveSnapshot(snapshot1)
        try sut.saveSnapshot(snapshot2)

        let loadedSnapshots = try sut.loadSnapshots()

        // Then: 应该按日期降序排列
        let testSnapshots = loadedSnapshots.filter {
            $0.id == snapshot1.id || $0.id == snapshot2.id || $0.id == snapshot3.id
        }
        XCTAssertGreaterThanOrEqual(testSnapshots.count, 3)

        // 验证排序
        for i in 0..<(testSnapshots.count - 1) {
            XCTAssertGreaterThanOrEqual(testSnapshots[i].date, testSnapshots[i + 1].date)
        }
    }

    // MARK: - 测试获取最新快照

    func testGetLatestSnapshot_ReturnsNewestSnapshot() throws {
        // Given: 多个快照
        let oldDate = Date().addingTimeInterval(-86400)
        let newDate = Date()

        let oldSnapshot = createTestSnapshot(date: oldDate)
        let newSnapshot = createTestSnapshot(date: newDate)

        try sut.saveSnapshot(oldSnapshot)
        try sut.saveSnapshot(newSnapshot)

        // When: 获取最新快照
        let latest = sut.getLatestSnapshot()

        // Then: 应该返回最新的快照
        XCTAssertEqual(latest?.id, newSnapshot.id)
    }

    // MARK: - 测试删除旧快照

    func testDeleteOldSnapshots_RemovesOldSnapshots() throws {
        // Given: 新旧快照
        let oldDate = Date().addingTimeInterval(-100 * 86400) // 100天前
        let newDate = Date()

        let oldSnapshot = createTestSnapshot(date: oldDate)
        let newSnapshot = createTestSnapshot(date: newDate)

        try sut.saveSnapshot(oldSnapshot)
        try sut.saveSnapshot(newSnapshot)

        // When: 删除超过 90 天的快照
        try sut.deleteOldSnapshots(olderThan: 90)

        // Then: 旧快照应该被删除，新快照应该保留
        let remainingSnapshots = try sut.loadSnapshots()
        XCTAssertFalse(remainingSnapshots.contains { $0.id == oldSnapshot.id })
        XCTAssertTrue(remainingSnapshots.contains { $0.id == newSnapshot.id })
    }

    func testDeleteOldSnapshots_WithZeroDays_DoesNotDelete() throws {
        // Given: 一个快照
        let snapshot = createTestSnapshot()
        try sut.saveSnapshot(snapshot)

        let snapshotsBefore = try sut.loadSnapshots()
        let countBefore = snapshotsBefore.count

        // When: 尝试删除 0 天前的快照（应该不删除任何东西）
        try sut.deleteOldSnapshots(olderThan: 0)

        // Then: 快照数量应该不变
        let snapshotsAfter = try sut.loadSnapshots()
        XCTAssertEqual(snapshotsAfter.count, countBefore)
    }

    func testInMemoryStorageService_SavesLoadsAndDeletesSnapshots() throws {
        let storage = InMemoryStorageService()
        let oldSnapshot = createTestSnapshot(date: Date().addingTimeInterval(-100 * 86400))
        let newSnapshot = createTestSnapshot(date: Date())

        try storage.saveSnapshot(oldSnapshot)
        try storage.saveSnapshot(newSnapshot)

        XCTAssertEqual(try storage.loadSnapshots().count, 2)
        XCTAssertEqual(storage.getLatestSnapshot()?.id, newSnapshot.id)

        try storage.deleteOldSnapshots(olderThan: 90)

        let remainingSnapshots = try storage.loadSnapshots()
        XCTAssertEqual(remainingSnapshots.map(\.id), [newSnapshot.id])
    }

    @MainActor
    func testSnapshotScheduler_StartIsIdempotent() async throws {
        let scanService = MockDiskScanService()
        let documentsURL = URL(fileURLWithPath: "/tmp/Documents")
        scanService.topLevelDirectories = [documentsURL]
        scanService.scannedItems[documentsURL] = .success(
            DiskItem(
                name: "Documents",
                path: documentsURL,
                size: 4_096,
                isDirectory: true,
                children: [],
                lastModified: Date()
            )
        )

        let permissionManager = MockPermissionManager()
        let scheduler = SnapshotScheduler(
            storageService: sut,
            scanService: scanService,
            permissionManager: permissionManager
        )

        scheduler.start(createImmediately: true)
        scheduler.start(createImmediately: true)

        let task = try XCTUnwrap(scheduler.snapshotTask)
        await task.value

        let snapshots = try sut.loadSnapshots()
        XCTAssertEqual(snapshots.count, 1)

        scheduler.stop()
    }

    @MainActor
    func testSnapshotScheduler_WithoutFullDiskAccess_DoesNotSaveSnapshot() async throws {
        let scanService = MockDiskScanService()
        let documentsURL = URL(fileURLWithPath: "/tmp/Documents")
        scanService.topLevelDirectories = [documentsURL]
        scanService.scannedItems[documentsURL] = .success(
            DiskItem(
                name: "Documents",
                path: documentsURL,
                size: 4_096,
                isDirectory: true,
                children: [],
                lastModified: Date()
            )
        )

        let permissionManager = MockPermissionManager()
        permissionManager.hasFullDiskAccessValue = false
        let scheduler = SnapshotScheduler(
            storageService: sut,
            scanService: scanService,
            permissionManager: permissionManager
        )

        scheduler.start(createImmediately: true)
        let task = try XCTUnwrap(scheduler.snapshotTask)
        await task.value

        XCTAssertTrue(try sut.loadSnapshots().isEmpty)
        scheduler.stop()
    }

    @MainActor
    func testSnapshotScheduler_WithPartialScan_DoesNotSaveSnapshot() async throws {
        let scanService = MockDiskScanService()
        let documentsURL = URL(fileURLWithPath: "/tmp/Documents")
        let documents = DiskItem(
            name: "Documents",
            path: documentsURL,
            size: 4_096,
            isDirectory: true,
            children: [],
            lastModified: Date()
        )
        scanService.topLevelDirectories = [documentsURL]
        scanService.scannedReports[documentsURL] = .success(
            DiskScanReport(item: documents, skippedPaths: ["/tmp/Documents/private"])
        )

        let permissionManager = MockPermissionManager()
        let scheduler = SnapshotScheduler(
            storageService: sut,
            scanService: scanService,
            permissionManager: permissionManager
        )

        scheduler.start(createImmediately: true)
        let task = try XCTUnwrap(scheduler.snapshotTask)
        await task.value

        XCTAssertTrue(try sut.loadSnapshots().isEmpty)
        scheduler.stop()
    }

    // MARK: - 辅助方法

    @MainActor
    func testSnapshotScheduler_StopCancelsInFlightScanWithoutSavingLateResult() async throws {
        let (scheduler, scanner, _) = makeSchedulerFixture()
        let started = expectation(description: "Scan started")
        scanner.onScanStarted = { started.fulfill() }
        scheduler.start(createImmediately: true)
        let task = try XCTUnwrap(scheduler.snapshotTask)
        await fulfillment(of: [started], timeout: 2)

        scheduler.stop()
        XCTAssertTrue(task.isCancelled)
        scanner.resumeNextScan()
        await task.value

        XCTAssertTrue(try sut.loadSnapshots().isEmpty)
    }

    @MainActor
    func testSnapshotScheduler_CoalescesChecksWhileScanning() async throws {
        let (scheduler, scanner, _) = makeSchedulerFixture()
        defer { scheduler.stop() }
        let started = expectation(description: "Scan started")
        scanner.onScanStarted = { started.fulfill() }
        scheduler.start(createImmediately: true)
        let task = try XCTUnwrap(scheduler.snapshotTask)
        await fulfillment(of: [started], timeout: 2)

        for _ in 0..<10 { scheduler.checkNow() }
        scanner.resumeNextScan()
        await task.value
        XCTAssertEqual(scanner.scanCalls, 1)
        XCTAssertEqual(try sut.loadSnapshots().count, 1)
    }

    @MainActor
    func testSnapshotScheduler_RestartDoesNotLetOldTaskClearNewTask() async throws {
        let (scheduler, scanner, _) = makeSchedulerFixture()
        defer { scheduler.stop() }
        let firstStarted = expectation(description: "First scan started")
        scanner.onScanStarted = { firstStarted.fulfill() }
        scheduler.start(createImmediately: true)
        let firstTask = try XCTUnwrap(scheduler.snapshotTask)
        await fulfillment(of: [firstStarted], timeout: 2)

        scheduler.stop()
        let secondStarted = expectation(description: "Second scan started")
        scanner.onScanStarted = { secondStarted.fulfill() }
        scheduler.start(createImmediately: true)
        let secondTask = try XCTUnwrap(scheduler.snapshotTask)
        await fulfillment(of: [secondStarted], timeout: 2)
        scanner.resumeNextScan()
        await firstTask.value
        XCTAssertNotNil(scheduler.snapshotTask)
        XCTAssertTrue(try sut.loadSnapshots().isEmpty)

        scheduler.checkNow()
        XCTAssertEqual(scanner.scanCalls, 2)
        scanner.resumeNextScan()
        await secondTask.value
        XCTAssertEqual(try sut.loadSnapshots().count, 1)
        XCTAssertNil(scheduler.snapshotTask)
    }

    @MainActor
    func testSnapshotScheduler_DoesNotOverwriteSnapshotSavedByForegroundScan() async throws {
        let (scheduler, scanner, _) = makeSchedulerFixture()
        defer { scheduler.stop() }
        let started = expectation(description: "Scan started")
        scanner.onScanStarted = { started.fulfill() }
        scheduler.start(createImmediately: true)
        let task = try XCTUnwrap(scheduler.snapshotTask)
        await fulfillment(of: [started], timeout: 2)

        let foregroundSnapshot = createTestSnapshot()
        try sut.saveSnapshot(foregroundSnapshot)
        scanner.resumeNextScan()
        await task.value
        XCTAssertEqual(try sut.loadSnapshots().map(\.id), [foregroundSnapshot.id])
    }

    @MainActor
    func testSnapshotScheduler_RevokedPermissionPreventsSavingInFlightResult() async throws {
        let (scheduler, scanner, permission) = makeSchedulerFixture()
        defer { scheduler.stop() }
        let started = expectation(description: "Scan started")
        scanner.onScanStarted = { started.fulfill() }
        scheduler.start(createImmediately: true)
        let task = try XCTUnwrap(scheduler.snapshotTask)
        await fulfillment(of: [started], timeout: 2)

        permission.hasFullDiskAccessValue = false
        scanner.resumeNextScan()
        await task.value
        XCTAssertTrue(try sut.loadSnapshots().isEmpty)
    }

    @MainActor
    func testSnapshotScheduler_FutureDatedHistoryDoesNotPreventTodaysSnapshot() async throws {
        try sut.saveSnapshot(createTestSnapshot(date: Date().addingTimeInterval(2 * 86400)))
        let (scheduler, scanner, _) = makeSchedulerFixture()
        defer { scheduler.stop() }
        scanner.suspendScans = false
        scheduler.start(createImmediately: true)
        let task = try XCTUnwrap(scheduler.snapshotTask)
        await task.value
        XCTAssertEqual(try sut.loadSnapshots().count, 2)

        scheduler.checkNow()
        let nextTask = try XCTUnwrap(scheduler.snapshotTask)
        await nextTask.value
        XCTAssertEqual(scanner.scanCalls, 1)
    }

    func testNewSnapshot_StoresSummaryWithoutRetainingLargeDirectoryTree() throws {
        let root = DiskItem(
            name: "Documents", path: URL(fileURLWithPath: "/Users/test/Documents"),
            size: 10_000, isDirectory: true,
            children: (0..<10_000).map { index in
                DiskItem(name: "file-\(index)", path: URL(fileURLWithPath: "/Users/test/Documents/file-\(index)"),
                         size: 1, isDirectory: false, lastModified: Date())
            }, lastModified: Date()
        )
        let snapshot = DiskSnapshot(date: Date(), totalSize: 20_000, availableSize: 10_000, topItems: [root])
        XCTAssertNil(snapshot.topItems.first?.children)
        XCTAssertEqual(snapshot.topItems.first?.id, root.id)
        XCTAssertEqual(snapshot.topItems.first?.size, 10_000)
        try sut.saveSnapshot(snapshot)
        let file = try XCTUnwrap(FileManager.default.contentsOfDirectory(at: testDirectory, includingPropertiesForKeys: nil).first)
        let data = try Data(contentsOf: file)
        XCTAssertLessThan(data.count, 4096)
        XCTAssertEqual(try sut.loadSnapshots().first?.topItems.first?.size, 10_000)
        print("Snapshot containing a 10,000-file directory: \(data.count) encoded bytes")
    }

    func testLoadSnapshots_AcceptsLegacyJSONWithNestedChildren() throws {
        struct LegacySnapshot: Encodable {
            let id: UUID
            let date: Date
            let totalSize: Int64
            let availableSize: Int64
            let topItems: [DiskItem]
        }
        let leaf = DiskItem(name: "file", path: URL(fileURLWithPath: "/Users/test/Documents/file"), size: 100,
                            isDirectory: false, lastModified: Date())
        let root = DiskItem(name: "Documents", path: URL(fileURLWithPath: "/Users/test/Documents"), size: 100,
                            isDirectory: true, children: [leaf], lastModified: Date())
        let legacy = LegacySnapshot(id: UUID(), date: Date(), totalSize: 1000, availableSize: 900, topItems: [root])
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(legacy).write(to: testDirectory.appendingPathComponent("snapshot_legacy.json"))

        let loaded = try XCTUnwrap(sut.loadSnapshots().first)
        XCTAssertEqual(loaded.id, legacy.id)
        XCTAssertEqual(loaded.topItems.first?.children?.first?.id, leaf.id)
        XCTAssertEqual(loaded.topItems.first?.size, 100)
    }

    func testDeleteOldSnapshots_UsesOriginalPathAfterTimeZoneChanges() throws {
        let previousTimeZone = NSTimeZone.default
        defer { NSTimeZone.default = previousTimeZone }
        NSTimeZone.default = try XCTUnwrap(TimeZone(secondsFromGMT: 14 * 3600))
        let snapshot = createTestSnapshot(date: Date().addingTimeInterval(-100 * 86400))
        try sut.saveSnapshot(snapshot)
        NSTimeZone.default = try XCTUnwrap(TimeZone(secondsFromGMT: -12 * 3600))

        try sut.deleteOldSnapshots(olderThan: 90)
        XCTAssertTrue(try sut.loadSnapshots().isEmpty)
    }

    @MainActor
    private func makeSchedulerFixture() -> (SnapshotScheduler, MockDiskScanService, MockPermissionManager) {
        let scanner = MockDiskScanService()
        let url = URL(fileURLWithPath: "/tmp/Documents")
        scanner.topLevelItems = [url]
        scanner.scannedItems[url] = .success(
            DiskItem(name: "Documents", path: url, size: 100, isDirectory: true, children: [], lastModified: Date())
        )
        scanner.suspendScans = true
        let permission = MockPermissionManager()
        let scheduler = SnapshotScheduler(storageService: sut, scanService: scanner, permissionManager: permission)
        return (scheduler, scanner, permission)
    }

    private func createTestSnapshot(date: Date = Date()) -> DiskSnapshot {
        let testItem = DiskItem(
            name: "TestFile",
            path: URL(fileURLWithPath: "/tmp/test"),
            size: 1024,
            isDirectory: false,
            lastModified: date
        )

        return DiskSnapshot(
            date: date,
            totalSize: 1000000,
            availableSize: 500000,
            topItems: [testItem]
        )
    }
}

private final class BackgroundStorageFileManager: FileManager {
    private(set) var listCount = 0

    override func contentsOfDirectory(at url: URL, includingPropertiesForKeys keys: [URLResourceKey]?, options mask: FileManager.DirectoryEnumerationOptions = []) throws -> [URL] {
        XCTAssertFalse(Thread.isMainThread, "Production history I/O must not block the UI")
        listCount += 1
        return try super.contentsOfDirectory(at: url, includingPropertiesForKeys: keys, options: mask)
    }

    override func removeItem(at url: URL) throws {
        XCTAssertFalse(Thread.isMainThread)
        try super.removeItem(at: url)
    }
}

extension StorageServiceTests {
    private final class DiagnosticStorage: SnapshotStoring {
        let base = InMemoryStorageService()
        var saveAttempts = 0
        var saveError: Error?
        var cleanupError: Error?
        var historyError: Error?

        func saveSnapshot(_ snapshot: DiskSnapshot) throws {
            saveAttempts += 1
            if let saveError { throw saveError }
            try base.saveSnapshot(snapshot)
        }

        func loadSnapshots() throws -> [DiskSnapshot] {
            if let historyError { throw historyError }
            return try base.loadSnapshots()
        }

        func deleteOldSnapshots(olderThan days: Int) throws {
            if let cleanupError { throw cleanupError }
            try base.deleteOldSnapshots(olderThan: days)
        }

        func getLatestSnapshot() -> DiskSnapshot? { base.getLatestSnapshot() }
    }

    @MainActor
    private final class DiagnosticFixture {
        let scanner = MockDiskScanService()
        let permission = MockPermissionManager()
        let storage = DiagnosticStorage()
        let scheduler: SnapshotScheduler
        let roots: [URL]

        init(date: @escaping () -> Date = Date.init, capacityFailure: Bool = false) {
            let home = FileManager.default.temporaryDirectory.standardizedFileURL.resolvingSymlinksInPath()
            roots = ["Home", "Applications", "Library"].map { home.appendingPathComponent($0) }
            let capture = UsageCaptureService(scanner: scanner, home: home, roots: roots, readCapacity: { _ in
                if capacityFailure { throw DiskHogError.invalidPath }
                return VolumeCapacity(volumeID: "test", total: 100, free: 20, important: nil, measuredAt: date())
            }, now: date)
            scheduler = SnapshotScheduler(storageService: storage, scanService: scanner, permissionManager: permission,
                                          captureService: capture, now: date)
            for url in roots {
                scanner.scannedItems[url] = .success(DiskItem(name: url.lastPathComponent, path: url, size: 10,
                                                              isDirectory: true, lastModified: date()))
            }
        }
    }

    @MainActor
    func testDiagnosticRootsPreserveOrderAllSkippedPathsAndBaseline() async throws {
        let startedAt = Calendar.current.startOfDay(for: Date()).addingTimeInterval(3600)
        var current = startedAt
        let f = DiagnosticFixture(date: { current })
        let scheduler = f.scheduler
        defer { scheduler.stop() }
        var baseline = createTestSnapshot(date: startedAt)
        baseline.source = .automatic
        try f.storage.base.saveSnapshot(baseline)
        let second = f.roots[1]
        let skipped = (1...4).map { second.appendingPathComponent("denied-\($0)").path }
        let item = try XCTUnwrap(f.scanner.scannedItems[second]).get()
        f.scanner.scannedReports[second] = .success(DiskScanReport(item: item, skippedPaths: skipped))
        scheduler.start()
        scheduler.scanNow()
        await scheduler.snapshotTask?.value

        let partial = try XCTUnwrap(scheduler.errorDiagnostics)
        XCTAssertEqual(partial.roots.map(\.path), f.roots.map(\.path))
        XCTAssertEqual(partial.roots.map(\.status), [.completed, .partial(skippedPaths: skipped), .pending])
        XCTAssertEqual(partial.phase, .scanning)
        XCTAssertEqual(partial.startedAt, startedAt)
        XCTAssertEqual(partial.source, .manual)
        XCTAssertEqual(f.scanner.scannedURLs, Array(f.roots.prefix(2)))
        XCTAssertEqual(scheduler.history.map(\.id), [baseline.id])
        XCTAssertEqual(try f.storage.loadSnapshots().map(\.id), [baseline.id])
        XCTAssertEqual(f.storage.saveAttempts, 0)

        scheduler.handleActivity()
        XCTAssertNil(scheduler.snapshotTask)
        XCTAssertEqual(scheduler.errorDiagnostics, partial)
        current = current.addingTimeInterval(16 * 60)
        scheduler.checkNow()
        let dailyCheck = try XCTUnwrap(scheduler.snapshotTask)
        await dailyCheck.value
        XCTAssertEqual(scheduler.status, "今日已记录")
        XCTAssertEqual(scheduler.errorDiagnostics, partial)
        XCTAssertEqual(f.scanner.scanCalls, 2)

        f.scanner.scannedReports[second] = .failure(DiskHogError.invalidPath)
        scheduler.scanNow()
        await scheduler.snapshotTask?.value
        let failed = try XCTUnwrap(scheduler.errorDiagnostics)
        XCTAssertNotEqual(failed.taskID, partial.taskID)
        XCTAssertEqual(failed.roots.map(\.status), [.completed, .failed(message: DiskHogError.invalidPath.localizedDescription), .pending])
        XCTAssertEqual(f.scanner.scannedURLs, Array(f.roots.prefix(2)) + Array(f.roots.prefix(2)))
        XCTAssertEqual(f.storage.saveAttempts, 0)

        f.storage.historyError = DiskHogError.invalidPath
        await scheduler.reloadHistory()
        XCTAssertTrue(try XCTUnwrap(scheduler.errorMessage).contains("无法读取历史记录"))
        XCTAssertNil(scheduler.errorDiagnostics)
        XCTAssertEqual(scheduler.scanDiagnostics, failed)
    }

    @MainActor
    func testCaptureCallbackCancellationStopsBeforeScannerEntry() async throws {
        let scanner = MockDiskScanService()
        let capture = UsageCaptureService(scanner: scanner)
        var frozenPaths: [String] = []
        let task = Task {
            try await capture.capture(startedAt: Date()) { event in
                switch event {
                case .started(let paths):
                    frozenPaths = paths
                    capture.includesSharedLibrary = true
                case .root(0, .scanning):
                    withUnsafeCurrentTask { $0?.cancel() }
                default:
                    XCTFail("Unexpected progress after cancellation")
                }
            }
        }
        do {
            _ = try await task.value
            XCTFail("Capture should propagate cancellation from its callback")
        } catch is CancellationError {}
        XCTAssertEqual(frozenPaths, [capture.home.path, "/Applications"])
        XCTAssertTrue(scanner.scannedURLs.isEmpty)
    }

    @MainActor
    func testCancelledRootWithLateScannerErrorAndSuccessfulManualRetry() async throws {
        let f = DiagnosticFixture()
        let scheduler = f.scheduler
        defer { scheduler.stop() }
        scheduler.start(createImmediately: true)
        await scheduler.snapshotTask?.value
        let baseline = try XCTUnwrap(scheduler.latestSnapshot)
        let first = expectation(description: "First root waiting")
        let second = expectation(description: "Second root waiting")
        f.scanner.suspendScans = true
        f.scanner.onScanStarted = { first.fulfill() }
        scheduler.scanNow()
        let task = try XCTUnwrap(scheduler.snapshotTask)
        await fulfillment(of: [first], timeout: 2)
        f.scanner.onScanStarted = { second.fulfill() }
        f.scanner.resumeNextScan()
        await fulfillment(of: [second], timeout: 2)
        XCTAssertEqual(scheduler.scanDiagnostics?.roots.map(\.status), [.completed, .scanning, .pending])
        f.scanner.scannedReports[f.roots[1]] = .failure(DiskHogError.invalidPath)
        scheduler.cancelScan()
        f.scanner.resumeNextScan()
        await task.value
        let cancelled = try XCTUnwrap(scheduler.errorDiagnostics)
        XCTAssertEqual(cancelled.phase, .cancelled)
        XCTAssertEqual(cancelled.roots.map(\.status), [.completed, .cancelled, .pending])
        XCTAssertEqual(scheduler.history.map(\.id), [baseline.id])
        XCTAssertEqual(f.storage.saveAttempts, 1)

        f.scanner.suspendScans = false
        f.scanner.scannedReports = [:]
        scheduler.scanNow()
        await scheduler.snapshotTask?.value
        let retry = try XCTUnwrap(scheduler.scanDiagnostics)
        XCTAssertNotEqual(retry.taskID, cancelled.taskID)
        XCTAssertEqual(retry.phase, .saved)
        XCTAssertEqual(retry.roots.map(\.status), [.completed, .completed, .completed])
        XCTAssertNil(scheduler.errorMessage)
        XCTAssertNil(scheduler.errorDiagnostics)
        XCTAssertEqual(f.storage.saveAttempts, 2)
        XCTAssertEqual(scheduler.history.count, 2)
        XCTAssertEqual(scheduler.history.first { $0.source == .automatic }?.id, baseline.id)
    }

    @MainActor
    func testRestartIgnoresLateRootReportAndOldCompletion() async throws {
        let f = DiagnosticFixture()
        let scheduler = f.scheduler
        defer { scheduler.stop() }
        f.scanner.suspendScans = true
        let oldStarted = expectation(description: "Old capture waiting")
        f.scanner.onScanStarted = { oldStarted.fulfill() }
        scheduler.start(createImmediately: true)
        let oldTask = try XCTUnwrap(scheduler.snapshotTask)
        await fulfillment(of: [oldStarted], timeout: 2)
        scheduler.stop()
        let cancelled = try XCTUnwrap(scheduler.scanDiagnostics)
        XCTAssertEqual(cancelled.roots.map(\.status), [.cancelled, .pending, .pending])

        let newStarted = expectation(description: "New capture waiting")
        f.scanner.onScanStarted = { newStarted.fulfill() }
        scheduler.start(createImmediately: true)
        let newTask = try XCTUnwrap(scheduler.snapshotTask)
        await fulfillment(of: [newStarted], timeout: 2)
        let active = try XCTUnwrap(scheduler.scanDiagnostics)
        XCTAssertNotEqual(active.taskID, cancelled.taskID)
        XCTAssertEqual(active.source, .automatic)
        XCTAssertEqual(active.roots.map(\.status), [.scanning, .pending, .pending])
        f.scanner.resumeNextScan()
        await oldTask.value
        XCTAssertEqual(scheduler.scanDiagnostics, active)
        XCTAssertNil(scheduler.errorMessage)
        XCTAssertTrue(scheduler.isScanning)
        XCTAssertEqual(f.storage.saveAttempts, 0)
        f.scanner.suspendScans = false
        f.scanner.resumeNextScan()
        await newTask.value
        XCTAssertEqual(scheduler.scanDiagnostics?.taskID, active.taskID)
        XCTAssertEqual(scheduler.scanDiagnostics?.phase, .saved)
        XCTAssertEqual(f.storage.saveAttempts, 1)
    }

    @MainActor
    func testStorageFailureAndCleanupWarningKeepCompletedRootDetails() async throws {
        let f = DiagnosticFixture()
        let scheduler = f.scheduler
        defer { scheduler.stop() }
        f.storage.saveError = DiskHogError.invalidPath
        scheduler.start(createImmediately: true)
        await scheduler.snapshotTask?.value
        let failure = try XCTUnwrap(scheduler.errorDiagnostics)
        XCTAssertEqual(failure.phase, .saving)
        XCTAssertEqual(failure.roots.map(\.status), [.completed, .completed, .completed])
        XCTAssertTrue(try XCTUnwrap(scheduler.errorMessage).contains("保存记录失败"))
        XCTAssertTrue(scheduler.history.isEmpty)
        XCTAssertTrue(try f.storage.loadSnapshots().isEmpty)

        f.storage.saveError = nil
        f.storage.cleanupError = DiskHogError.invalidPath
        scheduler.scanNow()
        await scheduler.snapshotTask?.value
        let warning = try XCTUnwrap(scheduler.errorDiagnostics)
        XCTAssertNotEqual(warning.taskID, failure.taskID)
        XCTAssertEqual(warning.phase, .cleanup)
        XCTAssertEqual(warning.roots, failure.roots)
        XCTAssertTrue(try XCTUnwrap(scheduler.errorMessage).contains("记录已保存，但旧记录清理失败"))
        XCTAssertEqual(scheduler.latestSnapshot?.source, .manual)
        XCTAssertEqual(try f.storage.loadSnapshots().map(\.id), scheduler.history.map(\.id))
        XCTAssertEqual(f.storage.saveAttempts, 2)
    }

    @MainActor
    func testCapacityFailureInFirstCaptureAndPreflightPermissionDenial() async throws {
        let f = DiagnosticFixture(capacityFailure: true)
        let scheduler = f.scheduler
        defer { scheduler.stop() }
        scheduler.start(createImmediately: true)
        await scheduler.snapshotTask?.value
        let failure = try XCTUnwrap(scheduler.errorDiagnostics)
        XCTAssertEqual(failure.phase, .readingCapacity)
        XCTAssertEqual(failure.roots.map(\.status), [.completed, .completed, .completed])
        XCTAssertTrue(try XCTUnwrap(scheduler.errorMessage).contains("读取磁盘容量失败"))
        XCTAssertTrue(scheduler.history.isEmpty)
        f.permission.hasFullDiskAccessValue = false
        scheduler.scanNow()
        await scheduler.snapshotTask?.value
        XCTAssertEqual(scheduler.status, "需要完全磁盘访问权限")
        XCTAssertNil(scheduler.errorDiagnostics)
        XCTAssertEqual(scheduler.scanDiagnostics, failure)
        XCTAssertEqual(f.scanner.scanCalls, 3)
        XCTAssertEqual(f.storage.saveAttempts, 0)
    }

    @MainActor
    func testRevokedPermissionAndDayChangeAfterCapturePreventStorage() async throws {
        var date = Date()
        let f = DiagnosticFixture(date: { date })
        let scheduler = f.scheduler
        defer { scheduler.stop() }
        f.scanner.suspendScans = true
        let started = expectation(description: "Permission check capture")
        f.scanner.onScanStarted = { started.fulfill() }
        scheduler.start(createImmediately: true)
        await fulfillment(of: [started], timeout: 2)
        f.permission.hasFullDiskAccessValue = false
        f.scanner.suspendScans = false
        f.scanner.resumeNextScan()
        await scheduler.snapshotTask?.value
        let revoked = try XCTUnwrap(scheduler.errorDiagnostics)
        XCTAssertEqual(revoked.phase, .verifyingPermission)
        XCTAssertEqual(revoked.roots.map(\.status), [.completed, .completed, .completed])
        XCTAssertTrue(try XCTUnwrap(scheduler.errorMessage).contains("复核磁盘权限失败"))
        XCTAssertEqual(f.storage.saveAttempts, 0)

        let restarted = expectation(description: "Day change capture")
        f.permission.hasFullDiskAccessValue = true
        f.scanner.suspendScans = true
        f.scanner.onScanStarted = { restarted.fulfill() }
        scheduler.scanNow()
        await fulfillment(of: [restarted], timeout: 2)
        date = date.addingTimeInterval(2 * 86400)
        f.scanner.suspendScans = false
        f.scanner.resumeNextScan()
        await scheduler.snapshotTask?.value
        XCTAssertEqual(scheduler.scanDiagnostics?.phase, .crossedDay)
        XCTAssertEqual(scheduler.scanDiagnostics?.roots, revoked.roots)
        XCTAssertNil(scheduler.errorDiagnostics)
        XCTAssertEqual(f.storage.saveAttempts, 0)
        XCTAssertTrue(scheduler.history.isEmpty)
    }
}
