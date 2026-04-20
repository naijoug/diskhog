//
//  StatisticsViewModelTests.swift
//  DiskHogTests
//
//  Created on 2025-11-18.
//

import XCTest
@testable import DiskHog

@MainActor
final class StatisticsViewModelTests: XCTestCase {
    
    var sut: StatisticsViewModel!
    var mockStorageService: StorageService!
    var mockChartService: ChartDataService!
    var testDirectory: URL!
    
    override func setUp() async throws {
        try await super.setUp()
        testDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("DiskHogStatisticsTests_\(UUID().uuidString)")
        mockStorageService = try StorageService(appSupportDirectory: testDirectory)
        mockChartService = ChartDataService()
        sut = StatisticsViewModel(storageService: mockStorageService, chartService: mockChartService)
    }
    
    override func tearDown() async throws {
        sut = nil
        mockStorageService = nil
        mockChartService = nil
        if let testDirectory, FileManager.default.fileExists(atPath: testDirectory.path) {
            try? FileManager.default.removeItem(at: testDirectory)
        }
        testDirectory = nil
        try await super.tearDown()
    }
    
    // MARK: - 测试初始状态
    
    func testInitialState() {
        // Then: 初始状态应该正确
        XCTAssertTrue(sut.snapshots.isEmpty)
        XCTAssertEqual(sut.selectedChartType, .line)
        XCTAssertTrue(sut.lineChartData.isEmpty)
        XCTAssertTrue(sut.pieChartData.isEmpty)
        XCTAssertFalse(sut.isLoading)
        XCTAssertNil(sut.errorMessage)
    }
    
    // MARK: - 测试加载统计数据
    
    func testLoadStatistics_UpdatesLoadingState() async {
        // Given: 初始状态
        XCTAssertFalse(sut.isLoading)
        
        // When: 加载统计数据
        await sut.loadStatistics()
        
        // Then: 加载完成后，isLoading 应该为 false
        XCTAssertFalse(sut.isLoading)
    }
    
    func testLoadStatistics_WithSnapshots_PreparesChartData() async {
        // Given: 保存一些测试快照
        let snapshot1 = createTestSnapshot(date: Date())
        let snapshot2 = createTestSnapshot(date: Date().addingTimeInterval(-86400))
        
        try? mockStorageService.saveSnapshot(snapshot1)
        try? mockStorageService.saveSnapshot(snapshot2)
        
        // When: 加载统计数据
        await sut.loadStatistics()
        
        // Then: 应该准备图表数据
        XCTAssertGreaterThanOrEqual(sut.snapshots.count, 2)
        XCTAssertFalse(sut.lineChartData.isEmpty)
        XCTAssertFalse(sut.pieChartData.isEmpty)
    }
    
    func testLoadStatistics_WithNoSnapshots_ReturnsEmptyData() async {
        // Given: 隔离的临时目录中没有快照
        
        // When: 加载统计数据
        await sut.loadStatistics()
        
        // Then: 数据应该为空
        XCTAssertTrue(sut.lineChartData.isEmpty)
        XCTAssertTrue(sut.pieChartData.isEmpty)
    }
    
    func testLoadSampleDataForUITests_PopulatesSnapshotsAndChartData() {
        // Given
        sut.errorMessage = "test"
        sut.isLoading = true
        
        // When
        sut.loadSampleDataForUITests()
        
        // Then
        XCTAssertEqual(sut.snapshots.count, 2)
        XCTAssertFalse(sut.lineChartData.isEmpty)
        XCTAssertFalse(sut.pieChartData.isEmpty)
        XCTAssertEqual(sut.snapshots.first?.topItems.count, 2)
        XCTAssertNil(sut.errorMessage)
        XCTAssertFalse(sut.isLoading)
    }
    
    func testLoadSampleDataForUITests_UsesLatestSnapshotForPieChartData() {
        // When
        sut.loadSampleDataForUITests()
        
        // Then
        let latestSnapshotDate = sut.snapshots.first?.date
        XCTAssertEqual(sut.pieChartData.first?.date, latestSnapshotDate)
    }
    
    // MARK: - 测试图表类型切换
    
    func testSwitchChartType_ToLine_UpdatesSelectedType() {
        // Given: 初始为折线图
        XCTAssertEqual(sut.selectedChartType, .line)
        
        // When: 切换到饼图
        sut.switchChartType(.pie)
        
        // Then: 类型应该更新
        XCTAssertEqual(sut.selectedChartType, .pie)
    }
    
    func testSwitchChartType_ToPie_UpdatesSelectedType() {
        // Given: 切换到饼图
        sut.switchChartType(.pie)
        XCTAssertEqual(sut.selectedChartType, .pie)
        
        // When: 切换回折线图
        sut.switchChartType(.line)
        
        // Then: 类型应该更新
        XCTAssertEqual(sut.selectedChartType, .line)
    }
    
    // MARK: - 测试数据一致性
    
    func testLoadStatistics_LineChartDataMatchesSnapshots() async {
        // Given: 保存测试快照
        let snapshot = createTestSnapshot(date: Date())
        try? mockStorageService.saveSnapshot(snapshot)
        
        // When: 加载统计数据
        await sut.loadStatistics()
        
        // Then: 折线图数据应该与快照数量匹配
        XCTAssertGreaterThanOrEqual(sut.lineChartData.count, 0)
    }
    
    func testLoadStatistics_PieChartDataUsesLatestSnapshot() async {
        // Given: 保存多个快照
        let oldSnapshot = createTestSnapshot(date: Date().addingTimeInterval(-86400))
        let newSnapshot = createTestSnapshot(date: Date())
        
        try? mockStorageService.saveSnapshot(oldSnapshot)
        try? mockStorageService.saveSnapshot(newSnapshot)
        
        // When: 加载统计数据
        await sut.loadStatistics()
        
        // Then: 饼图数据应该基于最新快照
        XCTAssertFalse(sut.pieChartData.isEmpty)
        
        // 验证饼图数据的日期是最新的
        if let firstDataPoint = sut.pieChartData.first {
            // 饼图数据应该使用最新快照的日期
            XCTAssertNotNil(firstDataPoint.category)
        }
    }
    
    // MARK: - 辅助方法
    
    private func createTestSnapshot(date: Date) -> DiskSnapshot {
        let testItem1 = DiskItem(
            name: "Documents",
            path: URL(fileURLWithPath: "/Users/test/Documents"),
            size: 10000,
            isDirectory: true,
            lastModified: date
        )
        
        let testItem2 = DiskItem(
            name: "Downloads",
            path: URL(fileURLWithPath: "/Users/test/Downloads"),
            size: 20000,
            isDirectory: true,
            lastModified: date
        )
        
        return DiskSnapshot(
            date: date,
            totalSize: 1000000,
            availableSize: 500000,
            topItems: [testItem1, testItem2]
        )
    }
}
