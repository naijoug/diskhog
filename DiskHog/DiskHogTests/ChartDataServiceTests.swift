//
//  ChartDataServiceTests.swift
//  DiskHogTests
//
//  Created on 2025-11-18.
//

import XCTest
@testable import DiskHog

final class ChartDataServiceTests: XCTestCase {
    
    var sut: ChartDataService!
    
    override func setUp() {
        super.setUp()
        sut = ChartDataService()
    }
    
    override func tearDown() {
        sut = nil
        super.tearDown()
    }
    
    // MARK: - 测试折线图数据准备
    
    func testPrepareLineChartData_WithEmptySnapshots_ReturnsEmptyArray() {
        // Given: 空快照数组
        let snapshots: [DiskSnapshot] = []
        
        // When: 准备折线图数据
        let result = sut.prepareLineChartData(from: snapshots)
        
        // Then: 应该返回空数组
        XCTAssertTrue(result.isEmpty)
    }
    
    func testPrepareLineChartData_WithSnapshots_ReturnsCorrectDataPoints() {
        // Given: 多个快照
        let snapshots = createTestSnapshots(count: 5)
        
        // When: 准备折线图数据
        let result = sut.prepareLineChartData(from: snapshots)
        
        // Then: 应该返回正确数量的数据点
        XCTAssertEqual(result.count, 5)
        
        // 验证数据点按日期排序
        for i in 0..<(result.count - 1) {
            XCTAssertLessThanOrEqual(result[i].date, result[i + 1].date)
        }
        
        // 验证已使用空间计算正确
        for (index, dataPoint) in result.enumerated() {
            let snapshot = snapshots[index]
            let expectedUsedSpace = snapshot.totalSize - snapshot.availableSize
            XCTAssertEqual(dataPoint.usedSpace, expectedUsedSpace)
        }
    }
    
    func testPrepareLineChartData_WithManySnapshots_SamplesData() {
        // Given: 超过 90 个快照
        let snapshots = createTestSnapshots(count: 120)
        
        // When: 准备折线图数据
        let result = sut.prepareLineChartData(from: snapshots)
        
        // Then: 应该进行采样，数据点不超过 91 个（90 + 最后一个）
        XCTAssertLessThanOrEqual(result.count, 91)
        XCTAssertGreaterThan(result.count, 0)
    }
    
    // MARK: - 测试饼图数据准备
    
    func testPreparePieChartData_WithSnapshot_ReturnsCategories() {
        // Given: 包含不同类型文件的快照
        let items = [
            createTestDiskItem(name: "Documents", path: "/Users/test/Documents", size: 1000),
            createTestDiskItem(name: "Downloads", path: "/Users/test/Downloads", size: 2000),
            createTestDiskItem(name: "Pictures", path: "/Users/test/Pictures", size: 3000)
        ]
        let snapshot = createTestSnapshot(topItems: items)
        
        // When: 准备饼图数据
        let result = sut.preparePieChartData(from: snapshot)
        
        // Then: 应该返回分类数据
        XCTAssertFalse(result.isEmpty)
        
        // 验证数据按大小降序排列
        for i in 0..<(result.count - 1) {
            XCTAssertGreaterThanOrEqual(result[i].usedSpace, result[i + 1].usedSpace)
        }
        
        // 验证所有数据点都有分类
        for dataPoint in result {
            XCTAssertNotNil(dataPoint.category)
        }
    }
    
    // MARK: - 测试分类聚合

    func testPreparePieChartData_WithZeroSizeItems_ReturnsNoSectors() {
        let item = createTestDiskItem(name: "empty.txt", path: "/Users/test/empty.txt", size: 0)
        XCTAssertTrue(sut.preparePieChartData(from: createTestSnapshot(topItems: [item])).isEmpty)
    }
    
    func testAggregateByCategory_WithMixedItems_GroupsCorrectly() {
        // Given: 不同类型的磁盘项
        let items = [
            createTestDiskItem(name: "doc.pdf", path: "/Users/test/Documents/doc.pdf", size: 1000),
            createTestDiskItem(name: "photo.jpg", path: "/Users/test/Pictures/photo.jpg", size: 2000),
            createTestDiskItem(name: "video.mp4", path: "/Users/test/Movies/video.mp4", size: 3000),
            createTestDiskItem(name: "app", path: "/Applications/app.app", size: 4000)
        ]
        
        // When: 按类别聚合
        let result = sut.aggregateByCategory(items: items)
        
        // Then: 应该正确分组
        XCTAssertFalse(result.isEmpty)
        
        // 验证总大小
        let totalSize = result.values.reduce(0, +)
        XCTAssertEqual(totalSize, 10000)
    }
    
    func testAggregateByCategory_WithSameCategory_SumsCorrectly() {
        // Given: 同一类别的多个项目
        let items = [
            createTestDiskItem(name: "doc1.pdf", path: "/Users/test/Documents/doc1.pdf", size: 1000),
            createTestDiskItem(name: "doc2.pdf", path: "/Users/test/Documents/doc2.pdf", size: 2000),
            createTestDiskItem(name: "doc3.txt", path: "/Users/test/Documents/doc3.txt", size: 3000)
        ]
        
        // When: 按类别聚合
        let result = sut.aggregateByCategory(items: items)
        
        // Then: 应该正确求和
        let documentsSize = result["文档"] ?? 0
        XCTAssertEqual(documentsSize, 6000)
    }
    
    func testAggregateByCategory_WithEmptyArray_ReturnsEmpty() {
        // Given: 空数组
        let items: [DiskItem] = []
        
        // When: 按类别聚合
        let result = sut.aggregateByCategory(items: items)
        
        // Then: 应该返回空字典
        XCTAssertTrue(result.isEmpty)
    }
    
    // MARK: - 测试文件分类

    func testCategorization_TopLevelDirectoriesMatchTheirCategories() {
        let cases: [(String, String)] = [
            ("Applications", "应用程序"), ("Documents", "文档"), ("Downloads", "下载"),
            ("Pictures", "媒体"), ("Movies", "媒体"), ("Music", "媒体"),
            ("Developer", "开发"), (".git", "开发"), ("Library/Caches", "开发"),
            ("Library", "系统"), ("Documents-old", "其他")
        ]
        for (path, category) in cases {
            let item = DiskItem(
                name: path, path: URL(fileURLWithPath: "/Users/test/\(path)"),
                size: 100, isDirectory: true, lastModified: Date()
            )
            XCTAssertEqual(sut.aggregateByCategory(items: [item]), [category: 100], path)
        }
    }

    func testCategorization_FileNamedAfterCategoryDoesNotActAsDirectory() {
        let item = createTestDiskItem(name: "Downloads", path: "/Users/test/Downloads", size: 100)
        XCTAssertEqual(sut.aggregateByCategory(items: [item]), ["其他": 100])
    }

    func testCategorization_ApplicationFiles() {
        // Given: 应用程序文件
        let appItem = createTestDiskItem(name: "Safari.app", path: "/Applications/Safari.app", size: 1000)
        let items = [appItem]
        
        // When: 聚合分类
        let result = sut.aggregateByCategory(items: items)
        
        // Then: 应该分类为应用程序
        XCTAssertNotNil(result["应用程序"])
    }
    
    func testCategorization_DocumentFiles() {
        // Given: 文档文件
        let docItem = createTestDiskItem(name: "report.pdf", path: "/Users/test/Documents/report.pdf", size: 1000)
        let items = [docItem]
        
        // When: 聚合分类
        let result = sut.aggregateByCategory(items: items)
        
        // Then: 应该分类为文档
        XCTAssertNotNil(result["文档"])
    }
    
    func testCategorization_MediaFiles() {
        // Given: 媒体文件
        let imageItem = createTestDiskItem(name: "photo.jpg", path: "/Users/test/Pictures/photo.jpg", size: 1000)
        let videoItem = createTestDiskItem(name: "movie.mp4", path: "/Users/test/Movies/movie.mp4", size: 2000)
        let audioItem = createTestDiskItem(name: "song.mp3", path: "/Users/test/Music/song.mp3", size: 500)
        let items = [imageItem, videoItem, audioItem]
        
        // When: 聚合分类
        let result = sut.aggregateByCategory(items: items)
        
        // Then: 应该分类为媒体
        XCTAssertNotNil(result["媒体"])
    }
    
    func testCategorization_DevelopmentFiles() {
        // Given: 开发文件
        let swiftItem = createTestDiskItem(name: "main.swift", path: "/Users/test/Projects/main.swift", size: 1000)
        let items = [swiftItem]
        
        // When: 聚合分类
        let result = sut.aggregateByCategory(items: items)
        
        // Then: 应该分类为开发
        XCTAssertNotNil(result["开发"])
    }
    
    // MARK: - 辅助方法
    
    private func createTestSnapshots(count: Int) -> [DiskSnapshot] {
        var snapshots: [DiskSnapshot] = []
        let baseDate = Date()
        
        for i in 0..<count {
            let date = baseDate.addingTimeInterval(Double(i) * 86400) // 每天一个
            let snapshot = DiskSnapshot(
                date: date,
                totalSize: 1000000,
                availableSize: 500000 - Int64(i * 1000),
                topItems: []
            )
            snapshots.append(snapshot)
        }
        
        return snapshots
    }
    
    private func createTestSnapshot(topItems: [DiskItem]) -> DiskSnapshot {
        return DiskSnapshot(
            date: Date(),
            totalSize: 1000000,
            availableSize: 500000,
            topItems: topItems
        )
    }
    
    private func createTestDiskItem(name: String, path: String, size: Int64) -> DiskItem {
        return DiskItem(
            name: name,
            path: URL(fileURLWithPath: path),
            size: size,
            isDirectory: false,
            lastModified: Date()
        )
    }
}
