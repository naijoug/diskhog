//
//  DiskScanServiceTests.swift
//  DiskHogTests
//
//  Created on 2025-11-18.
//

import XCTest
@testable import DiskHog

@MainActor
final class DiskScanServiceTests: XCTestCase {

    var sut: DiskScanService!
    var testDirectory: URL!

    override func setUp() async throws {
        try await super.setUp()
        sut = DiskScanService()

        // 创建测试目录结构
        testDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("DiskHogTests_\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: testDirectory, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        // 清理测试目录
        if FileManager.default.fileExists(atPath: testDirectory.path) {
            try? FileManager.default.removeItem(at: testDirectory)
        }
        sut = nil
        testDirectory = nil
        try await super.tearDown()
    }

    // MARK: - 测试目录扫描

    func testScanDirectory_WithEmptyDirectory_ReturnsEmptyChildren() async throws {
        // Given: 一个空目录
        let emptyDir = testDirectory.appendingPathComponent("EmptyFolder")
        try FileManager.default.createDirectory(at: emptyDir, withIntermediateDirectories: true)

        // When: 扫描该目录
        let result = try await sut.scanDirectory(at: emptyDir, maxDepth: 5)

        // Then: 返回的项目应该是目录，且没有子项
        XCTAssertTrue(result.isDirectory)
        XCTAssertEqual(result.name, "EmptyFolder")
        XCTAssertTrue(result.children?.isEmpty ?? true)
        XCTAssertEqual(result.size, 0)
    }

    func testScanDirectory_WithFiles_ReturnsCorrectSize() async throws {
        // Given: 包含文件的目录
        let testDir = testDirectory.appendingPathComponent("TestFolder")
        try FileManager.default.createDirectory(at: testDir, withIntermediateDirectories: true)

        let file1 = testDir.appendingPathComponent("file1.txt")
        let file2 = testDir.appendingPathComponent("file2.txt")
        let testData1 = Data(repeating: 0, count: 1024) // 1KB
        let testData2 = Data(repeating: 0, count: 2048) // 2KB
        try testData1.write(to: file1)
        try testData2.write(to: file2)

        // When: 扫描该目录
        let result = try await sut.scanDirectory(at: testDir, maxDepth: 5)

        // Then: 大小应该是所有文件的总和
        XCTAssertTrue(result.isDirectory)
        XCTAssertEqual(result.children?.count, 2)
        XCTAssertEqual(result.size, 3072) // 1KB + 2KB
    }

    func testScanDirectory_IncludesHiddenFilesAndDirectories() async throws {
        // Given
        let testDir = testDirectory.appendingPathComponent("HiddenItems")
        let hiddenDir = testDir.appendingPathComponent(".cache", isDirectory: true)
        try FileManager.default.createDirectory(at: hiddenDir, withIntermediateDirectories: true)

        let hiddenFile = testDir.appendingPathComponent(".large-temp")
        let nestedHiddenFile = hiddenDir.appendingPathComponent("artifact.bin")
        try Data(repeating: 0, count: 1024).write(to: hiddenFile)
        try Data(repeating: 0, count: 2048).write(to: nestedHiddenFile)

        // When
        let result = try await sut.scanDirectory(at: testDir, maxDepth: 5)

        // Then
        XCTAssertEqual(result.size, 3072)
        XCTAssertTrue(result.children?.contains { $0.name == ".large-temp" } ?? false)
        XCTAssertTrue(result.children?.contains { $0.name == ".cache" } ?? false)
    }

    func testScanDirectory_WithInvalidPath_ThrowsError() async {
        // Given: 一个不存在的路径
        let invalidPath = testDirectory.appendingPathComponent("NonExistent")

        // When/Then: 应该抛出错误
        do {
            _ = try await sut.scanDirectory(at: invalidPath, maxDepth: 5)
            XCTFail("应该抛出错误")
        } catch let error as DiskHogError {
            if case .invalidPath = error {
                // 预期的错误
            } else {
                XCTFail("错误类型不正确: \(error)")
            }
        } catch {
            XCTFail("错误类型不正确: \(error)")
        }
    }

    func testScanDirectory_WhenTaskCancelled_ThrowsCancellationError() async throws {
        // Given: 一个足够大的目录，确保取消有机会命中扫描过程
        let testDir = testDirectory.appendingPathComponent("CancellationTest")
        try FileManager.default.createDirectory(at: testDir, withIntermediateDirectories: true)

        for index in 0..<1_000 {
            let file = testDir.appendingPathComponent("file-\(index).txt")
            try Data(repeating: 0, count: 256).write(to: file)
        }

        // When
        let task = Task {
            try await sut.scanDirectoryWithReport(at: testDir, maxDepth: 5, useCache: false)
        }
        task.cancel()

        // Then
        do {
            _ = try await task.value
            XCTFail("取消后的扫描不应该成功")
        } catch is CancellationError {
            // Expected.
        } catch {
            XCTFail("取消应该保留为 CancellationError，实际错误: \(error)")
        }
    }

    // MARK: - 测试大小计算

    func testCalculateDirectorySize_WithMultipleFiles_ReturnsCorrectTotal() throws {
        // Given: 包含多个文件的目录
        let testDir = testDirectory.appendingPathComponent("SizeTest")
        try FileManager.default.createDirectory(at: testDir, withIntermediateDirectories: true)

        let file1 = testDir.appendingPathComponent("file1.txt")
        let file2 = testDir.appendingPathComponent("file2.txt")
        let file3 = testDir.appendingPathComponent("file3.txt")

        try Data(repeating: 0, count: 1000).write(to: file1)
        try Data(repeating: 0, count: 2000).write(to: file2)
        try Data(repeating: 0, count: 3000).write(to: file3)

        // When: 计算目录大小
        let size = try sut.calculateDirectorySize(at: testDir)

        // Then: 应该返回所有文件的总大小
        XCTAssertEqual(size, 6000)
    }

    func testCalculateDirectorySize_WithNestedDirectories_ReturnsCorrectTotal() throws {
        // Given: 嵌套目录结构
        let testDir = testDirectory.appendingPathComponent("NestedTest")
        let subDir = testDir.appendingPathComponent("SubFolder")
        try FileManager.default.createDirectory(at: subDir, withIntermediateDirectories: true)

        let file1 = testDir.appendingPathComponent("file1.txt")
        let file2 = subDir.appendingPathComponent("file2.txt")

        try Data(repeating: 0, count: 1500).write(to: file1)
        try Data(repeating: 0, count: 2500).write(to: file2)

        // When: 计算目录大小
        let size = try sut.calculateDirectorySize(at: testDir)

        // Then: 应该包含所有嵌套文件的大小
        XCTAssertEqual(size, 4000)
    }

    func testCalculateDirectorySize_IncludesHiddenFiles() throws {
        // Given
        let testDir = testDirectory.appendingPathComponent("HiddenSizeTest")
        try FileManager.default.createDirectory(at: testDir, withIntermediateDirectories: true)

        let hiddenFile = testDir.appendingPathComponent(".hidden")
        let visibleFile = testDir.appendingPathComponent("visible")
        try Data(repeating: 0, count: 700).write(to: hiddenFile)
        try Data(repeating: 0, count: 300).write(to: visibleFile)

        // When
        let size = try sut.calculateDirectorySize(at: testDir)

        // Then
        XCTAssertEqual(size, 1000)
    }

    // MARK: - 测试缓存机制

    func testScanDirectory_WithCache_ReusesResult() async throws {
        // Given: 一个已扫描的目录
        let testDir = testDirectory.appendingPathComponent("CacheTest")
        try FileManager.default.createDirectory(at: testDir, withIntermediateDirectories: true)

        let file = testDir.appendingPathComponent("file.txt")
        try Data(repeating: 0, count: 1024).write(to: file)

        // When: 第一次扫描
        let result1 = try await sut.scanDirectory(at: testDir, maxDepth: 5, useCache: true)

        // 修改文件（但缓存应该仍然有效）
        try Data(repeating: 0, count: 2048).write(to: file)

        // 第二次扫描（使用缓存）
        let result2 = try await sut.scanDirectory(at: testDir, maxDepth: 5, useCache: true)

        // Then: 两次结果应该相同（因为使用了缓存）
        XCTAssertEqual(result1.size, result2.size)
        XCTAssertEqual(result1.id, result2.id)
    }

    func testClearCache_RemovesCachedResults() async throws {
        // Given: 一个已缓存的扫描结果
        let testDir = testDirectory.appendingPathComponent("ClearCacheTest")
        try FileManager.default.createDirectory(at: testDir, withIntermediateDirectories: true)

        let file = testDir.appendingPathComponent("file.txt")
        try Data(repeating: 0, count: 1024).write(to: file)

        let result1 = try await sut.scanDirectory(at: testDir, maxDepth: 5, useCache: true)

        // When: 清除缓存并修改文件
        sut.clearCache()
        try Data(repeating: 0, count: 2048).write(to: file)

        let result2 = try await sut.scanDirectory(at: testDir, maxDepth: 5, useCache: false)

        // Then: 结果应该不同
        XCTAssertNotEqual(result1.size, result2.size)
    }
}
