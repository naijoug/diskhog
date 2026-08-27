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
    final class MockDiskScanService: DiskScanning {
        var topLevelDirectories: [URL] = []
        var topLevelItems: [URL]?
        var scannedItems: [URL: Result<DiskItem, Error>] = [:]
        var scannedReports: [URL: Result<DiskScanReport, Error>] = [:]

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

        try? await Task.sleep(nanoseconds: 300_000_000)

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
        try? await Task.sleep(nanoseconds: 300_000_000)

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
        try? await Task.sleep(nanoseconds: 300_000_000)

        XCTAssertTrue(try sut.loadSnapshots().isEmpty)
        scheduler.stop()
    }

    // MARK: - 辅助方法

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
