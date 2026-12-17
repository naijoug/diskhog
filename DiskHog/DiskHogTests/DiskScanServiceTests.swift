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

    func testScanReport_WhenFileDisappears_KeepsAccessibleSiblingsAndMarksPartial() async throws {
        let vanished = testDirectory.appendingPathComponent("vanishing.bin")
        try Data(repeating: 0, count: 64).write(to: vanished)
        try Data(repeating: 0, count: 32).write(to: testDirectory.appendingPathComponent("kept.bin"))
        sut = DiskScanService(fileManagerFactory: { RemovingMetadataFileManager(target: vanished) })

        let report = try await sut.scanDirectoryWithReport(at: testDirectory, useCache: false)

        XCTAssertFalse(report.isComplete)
        XCTAssertEqual(report.item.size, 32)
        XCTAssertEqual(report.item.children?.map(\.name), ["kept.bin"])
        XCTAssertEqual(report.skippedPaths.count, 1)
        XCTAssertEqual(URL(fileURLWithPath: try XCTUnwrap(report.skippedPaths.first)).lastPathComponent, "vanishing.bin")
    }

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

    func testScanDirectory_CreatesAndUsesFileManagerOffMainThread() async throws {
        try Data(repeating: 0, count: 128).write(to: testDirectory.appendingPathComponent("file"))
        sut = DiskScanService(fileManagerFactory: { BackgroundScanFileManager() })

        let report = try await sut.scanDirectoryWithReport(at: testDirectory, useCache: false)

        XCTAssertTrue(report.isComplete)
        XCTAssertEqual(report.item.size, 128)
        XCTAssertEqual(report.item.children?.count, 1)
    }

    // MARK: - 测试缓存机制

    func testMountedFilesystemsAreExcludedAtEveryDisplayDepth() async throws {
        let mount = testDirectory.appendingPathComponent("nested/mount", isDirectory: true)
        try FileManager.default.createDirectory(at: mount, withIntermediateDirectories: true)
        try Data(repeating: 1, count: 4096).write(to: mount.appendingPathComponent("external"))
        try Data(repeating: 1, count: 64).write(to: testDirectory.appendingPathComponent("local"))
        let mountPath = mount.standardizedFileURL.path
        for measurement in [DiskSizeMeasurement.logical, .allocated] {
            let scanner = DiskScanService(measurement: measurement, deviceIdentifier: { url in
                let path = url.standardizedFileURL.path
                XCTAssertFalse(path.hasPrefix(mountPath + "/"), "Do not descend into an excluded mount")
                return path == mountPath ? 2 : 1
            })
            let localSize = try await scanner.scanDirectory(at: testDirectory.appendingPathComponent("local")).size
            for depth in [0, 1, 5] {
                let report = try await scanner.scanDirectoryWithReport(at: testDirectory, maxDepth: depth, useCache: false)
                XCTAssertTrue(report.isComplete, "An excluded volume must not invalidate today's baseline")
                XCTAssertEqual(report.item.size, localSize)
                XCTAssertFalse(report.item.children?.first { $0.name == "nested" }?.children?.contains { $0.name == "mount" } ?? false)
            }
            XCTAssertEqual(try scanner.calculateDirectorySize(at: testDirectory), localSize)
        }
    }

    func testLargeHiddenDirectoryTree_ReportsExactTotalsAtBothDisplayDepths() async throws {
        let payload = Data(repeating: 0x41, count: 128)
        for directoryIndex in 0..<20 {
            let directory = testDirectory.appendingPathComponent(".cache-\(directoryIndex)", isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            for fileIndex in 0..<250 {
                try payload.write(to: directory.appendingPathComponent("file-\(fileIndex)"))
            }
        }

        for depth in [0, 5] {
            let started = ProcessInfo.processInfo.systemUptime
            let report = try await sut.scanDirectoryWithReport(at: testDirectory, maxDepth: depth, useCache: false)
            let elapsed = ProcessInfo.processInfo.systemUptime - started
            XCTAssertTrue(report.isComplete)
            XCTAssertEqual(report.item.size, 5_000 * 128)
            if depth == 5 {
                XCTAssertEqual(report.item.children?.count, 20)
                XCTAssertEqual(report.item.children?.reduce(0) { $0 + ($1.children?.count ?? 0) }, 5_000)
            } else {
                XCTAssertNil(report.item.children)
            }
            print("5,000-file scan at display depth \(depth): \(String(format: "%.3f", elapsed)) seconds")
        }
    }

    func testScanReport_RecordsUnreadableDirectoriesAtEveryDepth() async throws {
        let denied = testDirectory.appendingPathComponent("nested/denied", isDirectory: true)
        try FileManager.default.createDirectory(at: denied, withIntermediateDirectories: true)
        try Data(repeating: 0, count: 100).write(to: denied.appendingPathComponent("secret"))
        try Data(repeating: 0, count: 50).write(to: testDirectory.appendingPathComponent("visible"))
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: denied.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: denied.path) }
        XCTAssertThrowsError(try FileManager.default.contentsOfDirectory(atPath: denied.path))

        for depth in [0, 1, 5] {
            let report = try await sut.scanDirectoryWithReport(at: testDirectory, maxDepth: depth, useCache: false)
            XCTAssertFalse(report.isComplete, "Unreadable directory at display depth \(depth)")
            XCTAssertTrue(report.skippedPaths.contains {
                URL(fileURLWithPath: $0).resolvingSymlinksInPath() == denied.resolvingSymlinksInPath()
            })
            XCTAssertEqual(report.item.size, 50)
        }
    }

    func testScanReport_RetriesPartialResultAfterPermissionsChange() async throws {
        let denied = testDirectory.appendingPathComponent("denied", isDirectory: true)
        try FileManager.default.createDirectory(at: denied, withIntermediateDirectories: true)
        try Data(repeating: 0, count: 100).write(to: denied.appendingPathComponent("file"))
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: denied.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: denied.path) }
        let partial = try await sut.scanDirectoryWithReport(at: testDirectory)
        XCTAssertFalse(partial.isComplete)

        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: denied.path)
        let complete = try await sut.scanDirectoryWithReport(at: testDirectory)
        XCTAssertTrue(complete.isComplete)
        XCTAssertEqual(complete.item.size, 100)
    }

    func testScanCache_RespectsRequestedDisplayDepth() async throws {
        let nested = testDirectory.appendingPathComponent("nested", isDirectory: true)
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        try Data(repeating: 0, count: 100).write(to: nested.appendingPathComponent("file"))
        let shallow = try await sut.scanDirectory(at: testDirectory, maxDepth: 0)
        XCTAssertNil(shallow.children)

        let deep = try await sut.scanDirectory(at: testDirectory, maxDepth: 5)
        XCTAssertEqual(deep.children?.first?.children?.first?.name, "file")
        XCTAssertEqual(deep.size, shallow.size)

        sut.clearCache(for: testDirectory)
        try Data(repeating: 0, count: 200).write(to: nested.appendingPathComponent("file"))
        for depth in [0, 5] {
            let updated = try await sut.scanDirectory(at: testDirectory, maxDepth: depth)
            XCTAssertEqual(updated.size, 200)
        }
    }

    func testCancelledScan_DoesNotReturnCachedResult() async throws {
        _ = try await sut.scanDirectory(at: testDirectory)
        let task = Task { try await sut.scanDirectory(at: testDirectory) }
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("Cancelled scans must not succeed through the cache")
        } catch is CancellationError {
            // Expected.
        }
    }

    func testScanDirectory_CountsSymbolicLinksWithoutFollowingTargetsAtEveryDepth() async throws {
        let nested = testDirectory.appendingPathComponent("nested", isDirectory: true)
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        try Data(repeating: 0, count: 100).write(to: nested.appendingPathComponent("file"))
        let link = testDirectory.appendingPathComponent("link")
        let brokenLink = testDirectory.appendingPathComponent("broken")
        try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: "nested")
        try FileManager.default.createSymbolicLink(atPath: brokenLink.path, withDestinationPath: "missing")
        for depth in [0, 1, 5] {
            let report = try await sut.scanDirectoryWithReport(at: testDirectory, maxDepth: depth, useCache: false)
            XCTAssertTrue(report.isComplete)
            XCTAssertEqual(report.item.size, 100 + Int64("nested".utf8.count + "missing".utf8.count))
        }
        let report = try await sut.scanDirectoryWithReport(at: brokenLink)
        XCTAssertTrue(report.isComplete)
        XCTAssertFalse(report.item.isDirectory)
        XCTAssertEqual(report.item.size, Int64("missing".utf8.count))
    }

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

    func testExpectedUnreadableSystemOrOtherUserPath_DistinguishesOwnerAndOtherUIDs() throws {
        let restrictedDir = testDirectory.appendingPathComponent("root-only", isDirectory: true)
        try FileManager.default.createDirectory(at: restrictedDir, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: restrictedDir.path)

        let worldReadableDir = testDirectory.appendingPathComponent("tcc-like", isDirectory: true)
        try FileManager.default.createDirectory(at: worldReadableDir, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: worldReadableDir.path)

        let me = Darwin.geteuid()
        let someoneElse = me &+ 1

        // Owned by current user: never ignored even if unreadable.
        XCTAssertFalse(DiskScanService.isExpectedUnreadableSystemOrOtherUserPath(restrictedDir.path, currentUID: me))
        // Owned by another UID (e.g. root/daemon) with 0700: expected DAC restriction.
        XCTAssertTrue(DiskScanService.isExpectedUnreadableSystemOrOtherUserPath(restrictedDir.path, currentUID: someoneElse, currentGroups: []))
        // Owned by another UID with 0755 (world r-x, e.g. TCC folder): not a POSIX DAC block.
        XCTAssertFalse(DiskScanService.isExpectedUnreadableSystemOrOtherUserPath(worldReadableDir.path, currentUID: someoneElse, currentGroups: []))

        let epermError = NSError(
            domain: NSCocoaErrorDomain,
            code: NSFileReadNoPermissionError,
            userInfo: [NSUnderlyingErrorKey: NSError(domain: NSPOSIXErrorDomain, code: Int(EPERM))]
        )
        let eaccesError = NSError(
            domain: NSCocoaErrorDomain,
            code: NSFileReadNoPermissionError,
            userInfo: [NSUnderlyingErrorKey: NSError(domain: NSPOSIXErrorDomain, code: Int(EACCES))]
        )
        // Without Full Disk Access, EPERM on a 0755 folder (e.g. TCC) must NOT be ignored.
        XCTAssertFalse(DiskScanService.isExpectedUnreadablePath(worldReadableDir.path, error: epermError, hasFullDiskAccess: false, currentUID: someoneElse, currentGroups: []))
        // With live Full Disk Access, remaining kernel EPERM (e.g. /Library/Trial or user DataVault) IS ignored.
        XCTAssertTrue(DiskScanService.isExpectedUnreadablePath(worldReadableDir.path, error: epermError, hasFullDiskAccess: true, currentUID: someoneElse, currentGroups: []))
        XCTAssertTrue(DiskScanService.isExpectedUnreadablePath(restrictedDir.path, error: epermError, hasFullDiskAccess: true, currentUID: me))
        // Non-owner ACL block (EACCES despite 0755 mode bits) is ignored, while current-user EACCES is not.
        XCTAssertTrue(DiskScanService.isExpectedUnreadablePath(worldReadableDir.path, error: eaccesError, hasFullDiskAccess: true, currentUID: someoneElse, currentGroups: []))
        XCTAssertFalse(DiskScanService.isExpectedUnreadablePath(restrictedDir.path, error: eaccesError, hasFullDiskAccess: true, currentUID: me))
    }

    func testScanReport_IgnoresDataVaultDirectoryAtEveryDepthOnlyWhenFullDiskAccessIsActive() async throws {
        let dataVaultDir = testDirectory.appendingPathComponent("nested/Trial", isDirectory: true)
        let dataVaultChild = dataVaultDir.appendingPathComponent("locked.bin")
        try FileManager.default.createDirectory(at: dataVaultDir, withIntermediateDirectories: true)
        try Data(repeating: 9, count: 128).write(to: dataVaultChild)
        try Data(repeating: 1, count: 64).write(to: testDirectory.appendingPathComponent("visible.bin"))
        let blockedChildPath = dataVaultChild.resolvingSymlinksInPath().path

        let deviceCheck: @Sendable (URL) throws -> dev_t = { url in
            if url.resolvingSymlinksInPath().path == blockedChildPath {
                throw NSError(domain: NSPOSIXErrorDomain, code: Int(EPERM))
            }
            return try DiskScanService.fileSystemDevice(at: url)
        }

        let withFDA = DiskScanService(
            hasFullDiskAccessProvider: { true },
            fileManagerFactory: { DataVaultSimulatingFileManager(dataVaultURL: dataVaultDir) },
            deviceIdentifier: deviceCheck
        )
        for depth in [0, 1, 5] {
            let report = try await withFDA.scanDirectoryWithReport(at: testDirectory, maxDepth: depth, useCache: false)
            XCTAssertTrue(report.isComplete, "DataVault EPERM with FDA must not fail capture at depth \(depth)")
            XCTAssertEqual(report.item.size, 64)
        }

        let withoutFDA = DiskScanService(
            hasFullDiskAccessProvider: { false },
            fileManagerFactory: { DataVaultSimulatingFileManager(dataVaultURL: dataVaultDir) },
            deviceIdentifier: deviceCheck
        )
        for depth in [0, 1, 5] {
            let report = try await withoutFDA.scanDirectoryWithReport(at: testDirectory, maxDepth: depth, useCache: false)
            XCTAssertFalse(report.isComplete, "TCC EPERM without FDA must stay incomplete at depth \(depth)")
            XCTAssertFalse(report.skippedPaths.isEmpty)
        }
    }

    func testScanReport_WhenIgnoreVanishedFilesEnabled_SkipsTransientDeletedFiles() async throws {
        let vanished = testDirectory.appendingPathComponent("vanishing.bin")
        try Data(repeating: 0, count: 64).write(to: vanished)
        try Data(repeating: 0, count: 32).write(to: testDirectory.appendingPathComponent("kept.bin"))
        let scanner = DiskScanService(
            ignoreVanishedFiles: true,
            fileManagerFactory: { RemovingMetadataFileManager(target: vanished) }
        )

        let report = try await scanner.scanDirectoryWithReport(at: testDirectory, useCache: false)

        XCTAssertTrue(report.isComplete)
        XCTAssertEqual(report.item.size, 32)
        XCTAssertEqual(report.item.children?.map(\.name), ["kept.bin"])
    }

    func testScanReport_IgnoresProvablyEmptyOwnerModeDeniedDirectoryAtEveryDepth() async throws {
        let emptyDenied = testDirectory.appendingPathComponent("nested/empty-sandbox-cache", isDirectory: true)
        try FileManager.default.createDirectory(at: emptyDenied, withIntermediateDirectories: true)
        try Data(repeating: 0, count: 50).write(to: testDirectory.appendingPathComponent("visible"))
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: emptyDenied.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: emptyDenied.path) }

        XCTAssertEqual(DiskScanService.directoryEntryCount(at: emptyDenied.path), 0)
        XCTAssertTrue(DiskScanService.isExpectedUnreadableEmptyOwnerDirectory(emptyDenied.path))

        for depth in [0, 1, 5] {
            let report = try await sut.scanDirectoryWithReport(at: testDirectory, maxDepth: depth, useCache: false)
            XCTAssertTrue(report.isComplete, "Empty 0000 owner directory should not fail capture at depth \(depth)")
            XCTAssertEqual(report.item.size, 50)
            XCTAssertTrue(report.skippedPaths.isEmpty)
        }

        let productionReport = try await sut.scanDirectoryWithReport(
            at: testDirectory,
            maxDepth: 5,
            hotspotMaxDepth: 8,
            hotspotMinSize: 20 * 1024 * 1024,
            includeFiles: false,
            useCache: false
        )
        XCTAssertTrue(productionReport.isComplete)
        XCTAssertEqual(productionReport.item.size, 50)
    }
}

private final class DataVaultSimulatingFileManager: FileManager {
    private let dataVaultPath: String

    init(dataVaultURL: URL) {
        self.dataVaultPath = dataVaultURL.resolvingSymlinksInPath().path
        super.init()
    }

    override func contentsOfDirectory(
        at url: URL,
        includingPropertiesForKeys keys: [URLResourceKey]?,
        options mask: FileManager.DirectoryEnumerationOptions = []
    ) throws -> [URL] {
        if url.resolvingSymlinksInPath().path == dataVaultPath {
            throw NSError(
                domain: NSCocoaErrorDomain,
                code: NSFileReadNoPermissionError,
                userInfo: [NSUnderlyingErrorKey: NSError(domain: NSPOSIXErrorDomain, code: Int(EPERM))]
            )
        }
        return try super.contentsOfDirectory(at: url, includingPropertiesForKeys: keys, options: mask)
    }
}

private final class RemovingMetadataFileManager: FileManager {
    private let target: URL

    init(target: URL) {
        self.target = target.resolvingSymlinksInPath()
        super.init()
    }

    override func attributesOfItem(atPath path: String) throws -> [FileAttributeKey: Any] {
        if URL(fileURLWithPath: path).resolvingSymlinksInPath() == target {
            try FileManager.default.removeItem(at: target)
        }
        return try super.attributesOfItem(atPath: path)
    }
}

private final class BackgroundScanFileManager: FileManager {
    private let createdOnMainThread = Thread.isMainThread

    override func attributesOfItem(atPath path: String) throws -> [FileAttributeKey: Any] {
        XCTAssertFalse(createdOnMainThread, "The scan must create its file manager in the background task")
        XCTAssertFalse(Thread.isMainThread, "Recursive scanning must not block the main thread")
        return try super.attributesOfItem(atPath: path)
    }
}
