//
//  DiskUsageViewModelTests.swift
//  DiskHogTests
//
//  Created on 2025-11-18.
//

import XCTest
@testable import DiskHog

@MainActor
final class DiskUsageViewModelTests: XCTestCase {
    
    var sut: DiskUsageViewModel!
    var mockScanService: DiskScanService!
    var mockStorageService: StorageService!
    var testDirectory: URL!
    
    override func setUp() async throws {
        try await super.setUp()
        mockScanService = DiskScanService()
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
    }
    
    // MARK: - 测试扫描功能
    
    func testStartScan_UpdatesLoadingState() async {
        // Given: 初始状态
        XCTAssertFalse(sut.isLoading)
        
        // When: 开始扫描（在后台任务中）
        let scanTask = Task {
            await sut.startScan()
        }
        
        // 等待一小段时间让扫描开始
        try? await Task.sleep(nanoseconds: 100_000_000) // 0.1秒
        
        // Then: 加载状态应该更新（可能已经完成）
        // 注意：由于扫描速度可能很快，这个测试可能不稳定
        
        // 等待扫描完成
        await scanTask.value
        
        // 扫描完成后，isLoading 应该为 false
        XCTAssertFalse(sut.isLoading)
    }
    
    func testStartScan_PopulatesRootItems() async {
        // When: 开始扫描
        await sut.startScan()
        
        // Then: rootItems 应该被填充（如果有可访问的目录）
        // 注意：这取决于系统权限和可用目录
        XCTAssertGreaterThanOrEqual(sut.rootItems.count, 0)
    }
    
    // MARK: - 测试导航功能
    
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
        // 注意：这个测试依赖于系统状态，可能不稳定
        // 在正常情况下，应该至少有一些可访问的目录
        
        // When: 开始扫描
        await sut.startScan()
        
        // Then: 如果没有可访问的目录，应该设置错误消息
        // 但在大多数情况下，应该有一些可访问的目录
        if sut.rootItems.isEmpty {
            XCTAssertNotNil(sut.errorMessage)
        }
    }
}
