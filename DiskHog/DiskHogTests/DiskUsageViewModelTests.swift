//
//  DiskUsageViewModelTests.swift
//  DiskHogTests
//
//  Created on 2025-11-18.
//

import XCTest
import Combine
@testable import DiskHog

@MainActor
final class DiskUsageViewModelTests: XCTestCase {

    final class MockDiskScanService: DiskScanning {
        var topLevelDirectories: [URL] = []
        var topLevelItems: [URL]?
        var scannedItems: [URL: Result<DiskItem, Error>] = [:]
        var scannedReports: [URL: Result<DiskScanReport, Error>] = [:]
        var scanDelayNanos: UInt64 = 0
        var clearedAllCache = false
        var clearedURLs: [URL] = []
        var onScanStarted: (() -> Void)?
        var suspendScan = false
        var scanCalls = 0
        private var scanContinuation: CheckedContinuation<Void, Never>?

        func resumeScan() {
            scanContinuation?.resume()
            scanContinuation = nil
        }

        func scanDirectory(at url: URL, maxDepth: Int, useCache: Bool) async throws -> DiskItem {
            if scanDelayNanos > 0 {
                try? await Task.sleep(nanoseconds: scanDelayNanos)
            }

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
            scanCalls += 1
            if suspendScan {
                await withCheckedContinuation { continuation in
                    scanContinuation = continuation
                    onScanStarted?()
                }
            }
            if scanDelayNanos > 0 {
                try? await Task.sleep(nanoseconds: scanDelayNanos)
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

        func clearCache() {
            clearedAllCache = true
        }

        func clearCache(for url: URL) {
            clearedURLs.append(url)
        }

        func getTopLevelDirectories() -> [URL] {
            topLevelDirectories
        }

        func getTopLevelItems() -> [URL] {
            topLevelItems ?? topLevelDirectories
        }
    }

    var sut: DiskUsageViewModel!
    var mockScanService: MockDiskScanService!
    var mockStorageService: StorageService!
    var testDirectory: URL!

    override func setUp() async throws {
        try await super.setUp()
        mockScanService = MockDiskScanService()
        testDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("DiskHogUsageViewModelTests_\(UUID().uuidString)")
        mockStorageService = try StorageService(appSupportDirectory: testDirectory)
        sut = DiskUsageViewModel(scanService: mockScanService, storageService: mockStorageService)
    }

    override func tearDown() async throws {
        sut = nil
        mockScanService = nil
        mockStorageService = nil
        if let testDirectory, FileManager.default.fileExists(atPath: testDirectory.path) {
            try? FileManager.default.removeItem(at: testDirectory)
        }
        testDirectory = nil
        try await super.tearDown()
    }

    // MARK: - 测试初始状态

    func testInitialState() {
        // Then: 初始状态应该正确
        XCTAssertTrue(sut.rootItems.isEmpty)
        XCTAssertTrue(sut.currentPath.isEmpty)
        XCTAssertFalse(sut.isLoading)
        XCTAssertEqual(sut.scanProgress, 0.0)
        XCTAssertNil(sut.errorMessage)
        XCTAssertNil(sut.warningMessage)
    }

    // MARK: - 测试扫描功能

    func testStartScan_UpdatesLoadingState() async {
        // Given
        let documentsURL = URL(fileURLWithPath: "/tmp/Documents")
        mockScanService.topLevelDirectories = [documentsURL]
        mockScanService.scanDelayNanos = 200_000_000
        mockScanService.scannedItems[documentsURL] = .success(
            DiskItem(
                name: "Documents",
                path: documentsURL,
                size: 1000,
                isDirectory: true,
                children: [],
                lastModified: Date()
            )
        )

        // When
        let scanTask = Task {
            await sut.startScan()
        }

        try? await Task.sleep(nanoseconds: 50_000_000)

        // Then
        XCTAssertTrue(sut.isLoading)

        await scanTask.value
        XCTAssertFalse(sut.isLoading)
    }

    func testStartScan_PopulatesRootItems() async {
        // Given
        let documentsURL = URL(fileURLWithPath: "/tmp/Documents")
        let downloadsURL = URL(fileURLWithPath: "/tmp/Downloads")
        mockScanService.topLevelDirectories = [documentsURL, downloadsURL]
        mockScanService.scannedItems[documentsURL] = .success(
            DiskItem(
                name: "Documents",
                path: documentsURL,
                size: 4000,
                isDirectory: true,
                children: [],
                lastModified: Date()
            )
        )
        mockScanService.scannedItems[downloadsURL] = .success(
            DiskItem(
                name: "Downloads",
                path: downloadsURL,
                size: 2000,
                isDirectory: true,
                children: [],
                lastModified: Date()
            )
        )

        // When
        await sut.startScan()

        // Then
        XCTAssertEqual(sut.rootItems.map(\.name), ["Documents", "Downloads"])
        XCTAssertEqual(sut.rootItems.map(\.size), [4000, 2000])
    }

    func testStartScan_WithCompleteScan_SavesSnapshot() async throws {
        // Given
        let documentsURL = URL(fileURLWithPath: "/tmp/Documents")
        mockScanService.topLevelDirectories = [documentsURL]
        mockScanService.scannedItems[documentsURL] = .success(
            DiskItem(
                name: "Documents",
                path: documentsURL,
                size: 4000,
                isDirectory: true,
                children: [],
                lastModified: Date()
            )
        )

        // When
        await sut.startScan()

        // Then
        let snapshots = try mockStorageService.loadSnapshots()
        XCTAssertEqual(snapshots.count, 1)
        XCTAssertNil(sut.warningMessage)
    }

    func testStartScan_WithStorageFailure_KeepsScanResultsAndReportsWarningThenRecovers() async throws {
        let url = URL(fileURLWithPath: "/tmp/Documents")
        mockScanService.topLevelItems = [url]
        mockScanService.scannedItems[url] = .success(
            DiskItem(name: "Documents", path: url, size: 100, isDirectory: true, children: [], lastModified: Date())
        )
        try FileManager.default.removeItem(at: testDirectory)

        await sut.startScan()
        XCTAssertEqual(sut.rootItems.first?.size, 100)
        XCTAssertNil(sut.errorMessage)
        XCTAssertTrue(sut.warningMessage?.contains("无法保存历史快照") ?? false)

        try FileManager.default.createDirectory(at: testDirectory, withIntermediateDirectories: true)
        await sut.refreshData()
        XCTAssertNil(sut.warningMessage)
        XCTAssertEqual(try mockStorageService.loadSnapshots().count, 1)
    }

    func testStartScan_IncludesTopLevelFiles() async throws {
        // Given
        let documentsURL = URL(fileURLWithPath: "/tmp/Documents")
        let archiveURL = URL(fileURLWithPath: "/tmp/archive.zip")
        mockScanService.topLevelItems = [documentsURL, archiveURL]
        mockScanService.scannedItems[documentsURL] = .success(
            DiskItem(
                name: "Documents",
                path: documentsURL,
                size: 4000,
                isDirectory: true,
                children: [],
                lastModified: Date()
            )
        )
        mockScanService.scannedItems[archiveURL] = .success(
            DiskItem(
                name: "archive.zip",
                path: archiveURL,
                size: 9000,
                isDirectory: false,
                lastModified: Date()
            )
        )

        // When
        await sut.startScan()

        // Then
        XCTAssertEqual(sut.rootItems.map(\.name), ["archive.zip", "Documents"])
        XCTAssertEqual(sut.rootItems.map(\.isDirectory), [false, true])
        XCTAssertEqual(try mockStorageService.loadSnapshots().first?.topItems.map(\.name), ["archive.zip", "Documents"])
    }

    func testStartScan_WithPartialScan_SetsWarningAndSkipsSnapshot() async throws {
        // Given
        let documentsURL = URL(fileURLWithPath: "/tmp/Documents")
        let skippedPath = "/tmp/Documents/private"
        let documents = DiskItem(
            name: "Documents",
            path: documentsURL,
            size: 4000,
            isDirectory: true,
            children: [],
            lastModified: Date()
        )
        mockScanService.topLevelDirectories = [documentsURL]
        mockScanService.scannedReports[documentsURL] = .success(
            DiskScanReport(item: documents, skippedPaths: [skippedPath])
        )

        // When
        await sut.startScan()

        // Then
        XCTAssertEqual(sut.rootItems.map(\.name), ["Documents"])
        XCTAssertEqual(sut.warningMessage, "扫描结果不完整：1 个项目无法访问。历史快照已跳过保存。")
        XCTAssertTrue(try mockStorageService.loadSnapshots().isEmpty)
    }

    func testLoadSampleDataForUITests_PopulatesExpectedRootItems() {
        // Given
        sut.isLoading = true
        sut.errorMessage = "test"
        sut.scanProgress = 0.2

        // When
        sut.loadSampleDataForUITests()

        // Then
        XCTAssertEqual(sut.rootItems.count, 2)
        XCTAssertEqual(sut.rootItems.first?.name, "Documents")
        XCTAssertEqual(sut.rootItems.last?.name, "Downloads")
        XCTAssertEqual(sut.rootItems.first?.children?.first?.name, "report.pdf")
        XCTAssertTrue(sut.currentPath.isEmpty)
        XCTAssertFalse(sut.isLoading)
        XCTAssertNil(sut.errorMessage)
        XCTAssertEqual(sut.scanProgress, 1.0)
        XCTAssertNil(sut.warningMessage)
    }

    // MARK: - 测试导航功能

    func testCancelScan_DuringRootRefresh_PreservesPreviousResultsAndSkipsSnapshot() async throws {
        let item = makeSuspendedScanItem()
        sut.rootItems = [item]
        let started = expectation(description: "Root refresh started")
        mockScanService.onScanStarted = { started.fulfill() }
        let task = Task { await sut.refreshData() }
        await fulfillment(of: [started], timeout: 2)

        sut.cancelScan()
        mockScanService.resumeScan()
        await task.value

        XCTAssertFalse(sut.isLoading)
        XCTAssertEqual(sut.warningMessage, "扫描已取消")
        XCTAssertEqual(sut.rootItems.first?.id, item.id)
        XCTAssertTrue(try mockStorageService.loadSnapshots().isEmpty)
    }

    func testCancelScan_DuringDirectoryRefresh_PreservesCurrentDirectory() async {
        let item = makeSuspendedScanItem()
        sut.currentPath = [item]
        let started = expectation(description: "Directory refresh started")
        mockScanService.onScanStarted = { started.fulfill() }
        let task = Task { await sut.refreshData() }
        await fulfillment(of: [started], timeout: 2)

        sut.cancelScan()
        mockScanService.resumeScan()
        await task.value

        XCTAssertFalse(sut.isLoading)
        XCTAssertEqual(sut.warningMessage, "扫描已取消")
        XCTAssertEqual(sut.currentPath.first?.id, item.id)
    }

    func testCancelScan_DuringNavigation_DoesNotPushDirectoryOrStartDuplicateScan() async {
        let item = makeSuspendedScanItem()
        let started = expectation(description: "Navigation started")
        mockScanService.onScanStarted = { started.fulfill() }
        sut.navigateToItem(item)
        sut.navigateToItem(item)
        await fulfillment(of: [started], timeout: 2)
        XCTAssertEqual(mockScanService.scanCalls, 1)

        let finished = expectation(description: "Navigation stopped")
        let subscription = sut.$isLoading.filter { !$0 }.first().sink { _ in finished.fulfill() }
        defer { subscription.cancel() }
        sut.cancelScan()
        mockScanService.resumeScan()
        await fulfillment(of: [finished], timeout: 2)

        XCTAssertTrue(sut.currentPath.isEmpty)
        XCTAssertEqual(sut.warningMessage, "扫描已取消")
    }

    func testCancelParentTask_PropagatesToScanAndSkipsSnapshot() async throws {
        _ = makeSuspendedScanItem()
        let started = expectation(description: "Scan started")
        mockScanService.onScanStarted = { started.fulfill() }
        let task = Task { await sut.startScan() }
        await fulfillment(of: [started], timeout: 2)

        task.cancel()
        mockScanService.resumeScan()
        await task.value

        XCTAssertFalse(sut.isLoading)
        XCTAssertTrue(sut.rootItems.isEmpty)
        XCTAssertEqual(sut.warningMessage, "扫描已取消")
        XCTAssertTrue(try mockStorageService.loadSnapshots().isEmpty)
    }

    private func makeSuspendedScanItem() -> DiskItem {
        let url = URL(fileURLWithPath: "/tmp/Documents")
        let oldItem = DiskItem(name: "Documents", path: url, size: 100, isDirectory: true, lastModified: Date())
        let newItem = DiskItem(name: "Documents", path: url, size: 200, isDirectory: true, children: [], lastModified: Date())
        mockScanService.topLevelItems = [url]
        mockScanService.scannedReports[url] = .success(DiskScanReport(item: newItem))
        // Return even after cancellation to exercise the publication boundary.
        mockScanService.suspendScan = true
        return oldItem
    }

    func testNavigateToItem_WithDirectory_UpdatesCurrentPath() {
        // Given: 一个目录项
        let directoryItem = DiskItem(
            name: "TestDir",
            path: URL(fileURLWithPath: "/tmp/test"),
            size: 1000,
            isDirectory: true,
            children: [],
            lastModified: Date()
        )

        // When: 导航到该目录
        sut.navigateToItem(directoryItem)

        // Then: currentPath 应该包含该项目
        XCTAssertEqual(sut.currentPath.count, 1)
        XCTAssertEqual(sut.currentPath.first?.name, "TestDir")
    }

    func testNavigateToItem_WithSampleDirectoryChildren_NavigatesWithoutRescan() throws {
        // Given
        sut.loadSampleDataForUITests()
        let documents = try XCTUnwrap(sut.rootItems.first)

        // When
        sut.navigateToItem(documents)

        // Then
        XCTAssertEqual(sut.currentPath.count, 1)
        XCTAssertEqual(sut.currentPath.first?.name, "Documents")
        XCTAssertEqual(sut.currentPath.first?.children?.first?.name, "report.pdf")
    }

    func testNavigateToItem_WithSameDirectoryTwice_DoesNotDuplicateCurrentPath() throws {
        // Given
        sut.loadSampleDataForUITests()
        let documents = try XCTUnwrap(sut.rootItems.first)

        // When
        sut.navigateToItem(documents)
        sut.navigateToItem(documents)

        // Then
        XCTAssertEqual(sut.currentPath.count, 1)
        XCTAssertEqual(sut.currentPath.first?.name, "Documents")
    }

    func testNavigateToItem_WithFile_DoesNotNavigate() {
        // Given: 一个文件项
        let fileItem = DiskItem(
            name: "test.txt",
            path: URL(fileURLWithPath: "/tmp/test.txt"),
            size: 100,
            isDirectory: false,
            lastModified: Date()
        )

        // When: 尝试导航到文件
        sut.navigateToItem(fileItem)

        // Then: currentPath 应该保持为空
        XCTAssertTrue(sut.currentPath.isEmpty)
    }

    func testNavigateBack_RemovesLastPathComponent() {
        // Given: 已导航到某个目录
        let dir1 = DiskItem(
            name: "Dir1",
            path: URL(fileURLWithPath: "/tmp/dir1"),
            size: 1000,
            isDirectory: true,
            children: [],
            lastModified: Date()
        )
        let dir2 = DiskItem(
            name: "Dir2",
            path: URL(fileURLWithPath: "/tmp/dir1/dir2"),
            size: 500,
            isDirectory: true,
            children: [],
            lastModified: Date()
        )

        sut.navigateToItem(dir1)
        sut.navigateToItem(dir2)
        XCTAssertEqual(sut.currentPath.count, 2)

        // When: 返回上级
        sut.navigateBack()

        // Then: 路径应该减少一级
        XCTAssertEqual(sut.currentPath.count, 1)
        XCTAssertEqual(sut.currentPath.first?.name, "Dir1")
    }

    func testNavigateBack_WithEmptyPath_DoesNothing() {
        // Given: 空路径
        XCTAssertTrue(sut.currentPath.isEmpty)

        // When: 尝试返回
        sut.navigateBack()

        // Then: 路径应该保持为空
        XCTAssertTrue(sut.currentPath.isEmpty)
    }

    // MARK: - 测试错误处理

    func testStartScan_WithNoAccessibleDirectories_SetsErrorMessage() async {
        // Given
        let deniedURL = URL(fileURLWithPath: "/tmp/Denied")
        mockScanService.topLevelDirectories = [deniedURL]
        mockScanService.scannedItems[deniedURL] = .failure(
            DiskHogError.permissionDenied(path: deniedURL.path)
        )

        // When
        await sut.startScan()

        // Then
        XCTAssertTrue(sut.rootItems.isEmpty)
        XCTAssertEqual(sut.errorMessage, "无法扫描任何项目。请检查权限设置。")
    }

    func testRefreshData_AtRoot_ClearsAllCacheAndReloadsItems() async {
        // Given
        let documentsURL = URL(fileURLWithPath: "/tmp/Documents")
        mockScanService.topLevelDirectories = [documentsURL]
        mockScanService.scannedItems[documentsURL] = .success(
            DiskItem(
                name: "Documents",
                path: documentsURL,
                size: 3000,
                isDirectory: true,
                children: [],
                lastModified: Date()
            )
        )

        // When
        await sut.refreshData()

        // Then
        XCTAssertTrue(mockScanService.clearedAllCache)
        XCTAssertEqual(sut.rootItems.map(\.name), ["Documents"])
    }

    func testRefreshData_ForCurrentPath_ClearsDirectoryCacheAndReplacesItem() async {
        // Given
        let documentsURL = URL(fileURLWithPath: "/tmp/Documents")
        let staleItem = DiskItem(
            name: "Documents",
            path: documentsURL,
            size: 1000,
            isDirectory: true,
            children: [],
            lastModified: Date()
        )
        let refreshedItem = DiskItem(
            name: "Documents",
            path: documentsURL,
            size: 5000,
            isDirectory: true,
            children: [
                DiskItem(
                    name: "archive.zip",
                    path: documentsURL.appendingPathComponent("archive.zip"),
                    size: 5000,
                    isDirectory: false,
                    lastModified: Date()
                )
            ],
            lastModified: Date()
        )
        sut.currentPath = [staleItem]
        mockScanService.scannedItems[documentsURL] = .success(refreshedItem)

        // When
        await sut.refreshData()

        // Then
        XCTAssertEqual(mockScanService.clearedURLs, [documentsURL])
        XCTAssertEqual(sut.currentPath.first?.size, 5000)
        XCTAssertEqual(sut.currentPath.first?.children?.first?.name, "archive.zip")
    }

    func testRefreshData_UpdatesAncestorsAndSurvivesBackNavigation() async {
        let rootURL = URL(fileURLWithPath: "/tmp/Documents")
        let nestedURL = rootURL.appendingPathComponent("nested")
        let stale = DiskItem(name: "nested", path: nestedURL, size: 100, isDirectory: true, children: [], lastModified: Date())
        let root = DiskItem(name: "Documents", path: rootURL, size: 150, isDirectory: true, children: [stale], lastModified: Date())
        let fresh = DiskItem(name: "nested", path: nestedURL, size: 300, isDirectory: true, children: [], lastModified: Date())
        sut.rootItems = [root]
        sut.currentPath = [root, stale]
        mockScanService.scannedItems[nestedURL] = .success(fresh)

        await sut.refreshData()
        sut.navigateBack()
        XCTAssertEqual(sut.currentPath.last?.size, 350)
        XCTAssertEqual(sut.currentPath.last?.children?.first?.size, 300)
        sut.navigateBack()
        XCTAssertEqual(sut.rootItems.first?.size, 350)
        sut.navigateToItem(sut.rootItems[0])
        XCTAssertEqual(sut.currentPath.last?.children?.first?.id, fresh.id)
    }

    func testRealScan_RecoveryFromUnreadableHiddenDirectoryPersistsCompleteSnapshot() async throws {
        let fileManager = FileManager.default
        let home = testDirectory.appendingPathComponent("home", isDirectory: true)
        let hidden = home.appendingPathComponent(".cache/one/two/three/four/five/denied", isDirectory: true)
        try fileManager.createDirectory(at: hidden, withIntermediateDirectories: true)
        try Data(repeating: 0, count: 64).write(to: hidden.appendingPathComponent("payload"))
        try Data(repeating: 0, count: 32).write(to: home.appendingPathComponent("visible.bin"))
        try fileManager.createSymbolicLink(atPath: home.appendingPathComponent("broken").path, withDestinationPath: "missing")
        try fileManager.setAttributes([.posixPermissions: 0o000], ofItemAtPath: hidden.path)
        defer { try? fileManager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: hidden.path) }
        sut = DiskUsageViewModel(scanService: DiskScanService(homeDirectory: home), storageService: mockStorageService)

        await sut.startScan()
        XCTAssertNil(sut.errorMessage)
        XCTAssertNotNil(sut.warningMessage)
        XCTAssertTrue(try mockStorageService.loadSnapshots().isEmpty)

        try fileManager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: hidden.path)
        await sut.refreshData()
        XCTAssertNil(sut.errorMessage)
        XCTAssertNil(sut.warningMessage)
        XCTAssertEqual(sut.rootItems.map(\.name), [".cache", "visible.bin", "broken"])
        XCTAssertEqual(sut.rootItems.reduce(0) { $0 + $1.size }, 103)

        let reloadedStorage = try StorageService(appSupportDirectory: testDirectory)
        let snapshots = try reloadedStorage.loadSnapshots()
        XCTAssertEqual(snapshots.count, 1)
        XCTAssertEqual(snapshots.first?.topItems.map(\.size), [64, 32, 7])
        let statistics = StatisticsViewModel(storageService: reloadedStorage, chartService: ChartDataService())
        await statistics.loadStatistics()
        XCTAssertEqual(statistics.lineChartData.count, 1)
        XCTAssertEqual(statistics.pieChartData.reduce(0) { $0 + $1.usedSpace }, 103)
    }
}
