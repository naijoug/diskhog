//
//  DiskScanService.swift
//  DiskHog
//
//  Created on 2025-11-18.
//

import Foundation
import Combine
import Darwin

enum DiskSizeMeasurement: String { case logical, allocated }

@MainActor
protocol DiskScanning: AnyObject {
    var measurement: DiskSizeMeasurement { get }
    func scanDirectory(at url: URL, maxDepth: Int, useCache: Bool) async throws -> DiskItem
    func scanDirectoryWithReport(at url: URL, maxDepth: Int, useCache: Bool) async throws -> DiskScanReport
    func scanDirectoryWithReport(
        at url: URL,
        maxDepth: Int,
        hotspotMaxDepth: Int?,
        hotspotMinSize: Int64,
        useCache: Bool
    ) async throws -> DiskScanReport
    func scanDirectoryWithReport(
        at url: URL,
        maxDepth: Int,
        hotspotMaxDepth: Int?,
        hotspotMinSize: Int64,
        includeFiles: Bool,
        useCache: Bool
    ) async throws -> DiskScanReport
    func clearCache()
    func clearCache(for url: URL)
    func getTopLevelItems() -> [URL]
    func getTopLevelDirectories() -> [URL]
}

extension DiskScanning {
    var measurement: DiskSizeMeasurement { .logical }
    func scanDirectory(at url: URL, maxDepth: Int = 5, useCache: Bool = true) async throws -> DiskItem {
        try await scanDirectory(at: url, maxDepth: maxDepth, useCache: useCache)
    }

    func scanDirectoryWithReport(at url: URL, maxDepth: Int = 5, useCache: Bool = true) async throws -> DiskScanReport {
        let item = try await scanDirectory(at: url, maxDepth: maxDepth, useCache: useCache)
        return DiskScanReport(item: item)
    }

    func scanDirectoryWithReport(
        at url: URL,
        maxDepth: Int,
        hotspotMaxDepth: Int?,
        hotspotMinSize: Int64,
        useCache: Bool
    ) async throws -> DiskScanReport {
        try await scanDirectoryWithReport(at: url, maxDepth: maxDepth, useCache: useCache)
    }

    func scanDirectoryWithReport(
        at url: URL,
        maxDepth: Int,
        hotspotMaxDepth: Int?,
        hotspotMinSize: Int64,
        includeFiles: Bool,
        useCache: Bool
    ) async throws -> DiskScanReport {
        try await scanDirectoryWithReport(
            at: url,
            maxDepth: maxDepth,
            hotspotMaxDepth: hotspotMaxDepth,
            hotspotMinSize: hotspotMinSize,
            useCache: useCache
        )
    }

    func getTopLevelItems() -> [URL] {
        getTopLevelDirectories()
    }
}

/// 单次目录扫描结果，包含扫描树和覆盖率信息。
struct DiskScanReport {
    let item: DiskItem
    let skippedPaths: [String]

    var isComplete: Bool {
        skippedPaths.isEmpty
    }

    init(item: DiskItem, skippedPaths: [String] = []) {
        self.item = item
        self.skippedPaths = skippedPaths
    }
}

/// 磁盘扫描服务，负责扫描文件系统并计算磁盘占用
@MainActor
class DiskScanService: ObservableObject, DiskScanning {
    let measurement: DiskSizeMeasurement
    let ignoreVanishedFiles: Bool
    private let homeDirectory: URL
    private let fileManager: FileManager
    private let fileManagerFactory: @Sendable () -> FileManager
    private let deviceIdentifier: @Sendable (URL) throws -> dev_t
    private let hasFullDiskAccessProvider: @Sendable () -> Bool

    /// 工厂每次调用都应返回新实例，避免主 actor 与并发扫描共享文件管理器。
    init(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        measurement: DiskSizeMeasurement = .logical,
        ignoreVanishedFiles: Bool = false,
        hasFullDiskAccessProvider: @escaping @Sendable () -> Bool = { DiskScanService.processHasLiveFullDiskAccess() },
        fileManagerFactory: @escaping @Sendable () -> FileManager = { FileManager() },
        deviceIdentifier: @escaping @Sendable (URL) throws -> dev_t = { try DiskScanService.fileSystemDevice(at: $0) }
    ) {
        self.deviceIdentifier = deviceIdentifier
        self.measurement = measurement
        self.ignoreVanishedFiles = ignoreVanishedFiles
        self.hasFullDiskAccessProvider = hasFullDiskAccessProvider
        self.homeDirectory = homeDirectory
        self.fileManager = fileManagerFactory()
        self.fileManagerFactory = fileManagerFactory
    }

    /// 扫描进度（0.0 到 1.0）
    @Published var scanProgress: Double = 0.0

    /// 是否正在扫描
    @Published var isScanning: Bool = false

    // MARK: - 缓存机制

    /// 扫描缓存，存储已扫描的目录结果
    private var scanCache: [URL: CachedScanResult] = [:]

    /// 缓存有效期（5 分钟）
    private let cacheValidityDuration: TimeInterval = 5 * 60

    /// 缓存的扫描结果
    private struct CachedScanResult {
        let report: DiskScanReport
        let timestamp: Date
        let maxDepth: Int

        /// 检查缓存是否仍然有效
        func isValid(validityDuration: TimeInterval) -> Bool {
            return Date().timeIntervalSince(timestamp) < validityDuration
        }
    }

    /// 扫描指定目录
    /// - Parameters:
    ///   - url: 要扫描的目录 URL
    ///   - maxDepth: 最大扫描深度（默认 5 层）
    ///   - useCache: 是否使用缓存（默认 true）
    /// - Returns: 包含目录结构和大小信息的 DiskItem
    func scanDirectory(at url: URL, maxDepth: Int = 5, useCache: Bool = true) async throws -> DiskItem {
        try await scanDirectoryWithReport(at: url, maxDepth: maxDepth, useCache: useCache).item
    }

    /// 扫描指定目录并返回覆盖率报告。
    /// - Parameters:
    ///   - url: 要扫描的目录 URL
    ///   - maxDepth: 最大显示深度（默认 5 层）
    ///   - useCache: 是否使用缓存（默认 true）
    /// - Returns: 包含目录结构、大小和跳过路径的扫描报告
    func scanDirectoryWithReport(at url: URL, maxDepth: Int = 5, useCache: Bool = true) async throws -> DiskScanReport {
        try await scanDirectoryWithReport(
            at: url,
            maxDepth: maxDepth,
            hotspotMaxDepth: nil,
            hotspotMinSize: 20 * 1024 * 1024,
            useCache: useCache
        )
    }

    func scanDirectoryWithReport(
        at url: URL,
        maxDepth: Int,
        hotspotMaxDepth: Int?,
        hotspotMinSize: Int64,
        useCache: Bool
    ) async throws -> DiskScanReport {
        try await scanDirectoryWithReport(
            at: url,
            maxDepth: maxDepth,
            hotspotMaxDepth: hotspotMaxDepth,
            hotspotMinSize: hotspotMinSize,
            includeFiles: true,
            useCache: useCache
        )
    }

    func scanDirectoryWithReport(
        at url: URL,
        maxDepth: Int,
        hotspotMaxDepth: Int?,
        hotspotMinSize: Int64,
        includeFiles: Bool,
        useCache: Bool
    ) async throws -> DiskScanReport {
        try Task.checkCancellation()
        Logger.shared.info("开始扫描目录: \(url.path)")

        if !scanCache.isEmpty {
            scanCache = scanCache.filter { $0.value.isValid(validityDuration: cacheValidityDuration) }
        }

        if useCache, includeFiles, hotspotMaxDepth == nil, let cachedResult = scanCache[url],
           cachedResult.maxDepth == maxDepth,
           cachedResult.isValid(validityDuration: cacheValidityDuration) {
            Logger.shared.info("使用缓存结果: \(url.path)")
            return cachedResult.report
        }

        isScanning = true
        scanProgress = 0.0

        defer {
            isScanning = false
            scanProgress = 1.0
        }

        do {
            try Task.checkCancellation()
            let result = try await Self.performScan(
                at: url,
                maxDepth: maxDepth,
                hotspotMaxDepth: hotspotMaxDepth,
                hotspotMinSize: hotspotMinSize,
                includeFiles: includeFiles,
                measurement: measurement,
                ignoreVanishedFiles: ignoreVanishedFiles,
                hasFullDiskAccessProvider: hasFullDiskAccessProvider,
                fileManagerFactory: fileManagerFactory,
                deviceIdentifier: deviceIdentifier
            )
            try Task.checkCancellation()

            // 权限恢复后必须重新扫描，不能复用不完整的结果。
            if hotspotMaxDepth == nil && includeFiles {
                if result.isComplete {
                    scanCache[url] = CachedScanResult(report: result, timestamp: Date(), maxDepth: maxDepth)
                } else {
                    scanCache.removeValue(forKey: url)
                }
            }

            Logger.shared.info("扫描完成: \(url.path), 大小: \(result.item.size) 字节, 跳过: \(result.skippedPaths.count)")
            return result
        } catch is CancellationError {
            Logger.shared.info("扫描已取消: \(url.path)")
            throw CancellationError()
        } catch let error as DiskHogError {
            Logger.shared.error("扫描失败: \(error.localizedDescription)")
            throw error
        } catch {
            Logger.shared.error("扫描失败: \(error.localizedDescription)")
            throw DiskHogError.scanFailed(reason: error.localizedDescription)
        }
    }

    /// 清除扫描缓存
    func clearCache() {
        scanCache.removeAll()
        Logger.shared.info("扫描缓存已清除")
    }

    /// 清除指定 URL 的缓存
    func clearCache(for url: URL) {
        scanCache.removeValue(forKey: url)
        Logger.shared.info("已清除缓存: \(url.path)")
    }

    /// 在后台任务中执行扫描，避免阻塞主 actor。
    private nonisolated static func performScan(
        at url: URL,
        maxDepth: Int,
        hotspotMaxDepth: Int?,
        hotspotMinSize: Int64,
        includeFiles: Bool,
        measurement: DiskSizeMeasurement,
        ignoreVanishedFiles: Bool,
        hasFullDiskAccessProvider: @escaping @Sendable () -> Bool,
        fileManagerFactory: @escaping @Sendable () -> FileManager,
        deviceIdentifier: @escaping @Sendable (URL) throws -> dev_t
    ) async throws -> DiskScanReport {
        let scanTask = Task.detached(priority: .userInitiated) {
            // 文件管理器在后台任务内创建和使用，不跨 actor 传递。
            let fileManager = fileManagerFactory()
            let hasFullDiskAccess = hasFullDiskAccessProvider()
            let rootDevice = try deviceIdentifier(url)
            var skippedPaths: [String] = []
            let item = try scanDirectoryRecursive(
                at: url,
                currentDepth: 0,
                maxDepth: maxDepth,
                hotspotMaxDepth: hotspotMaxDepth,
                hotspotMinSize: hotspotMinSize,
                includeFiles: includeFiles,
                measurement: measurement,
                ignoreVanishedFiles: ignoreVanishedFiles,
                hasFullDiskAccess: hasFullDiskAccess,
                fileManager: fileManager,
                rootDevice: rootDevice, deviceIdentifier: deviceIdentifier,
                skippedPaths: &skippedPaths
            )
            return DiskScanReport(item: item, skippedPaths: skippedPaths)
        }

        return try await withTaskCancellationHandler {
            try await scanTask.value
        } onCancel: {
            scanTask.cancel()
        }
    }

    /// 递归扫描目录的内部实现
    private nonisolated static func scanDirectoryRecursive(
        at url: URL,
        currentDepth: Int,
        maxDepth: Int,
        hotspotMaxDepth: Int?,
        hotspotMinSize: Int64,
        includeFiles: Bool,
        measurement: DiskSizeMeasurement,
        ignoreVanishedFiles: Bool,
        hasFullDiskAccess: Bool,
        fileManager: FileManager,
        rootDevice: dev_t,
        deviceIdentifier: @Sendable (URL) throws -> dev_t,
        skippedPaths: inout [String]
    ) throws -> DiskItem {
        try Task.checkCancellation()

        // 获取文件属性
        let attributes: [FileAttributeKey: Any]
        do {
            attributes = try fileManager.attributesOfItem(atPath: url.path)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            throw DiskHogError.invalidPath
        } catch {
            if currentDepth > 0 {
                throw error
            }
            Logger.shared.warning("无法获取文件属性: \(url.path) - \(error.localizedDescription)")
            throw DiskHogError.permissionDenied(path: url.path)
        }

        let modificationDate = attributes[.modificationDate] as? Date ?? Date()
        let isDirectory = (attributes[.type] as? FileAttributeType) == .typeDirectory

        var children: [DiskItem]? = nil
        var totalSize: Int64 = 0
        let effectiveMaxDepth = max(maxDepth, hotspotMaxDepth ?? maxDepth)

        if isDirectory && currentDepth < effectiveMaxDepth {
            // 扫描子目录
            do {
                let contents = try fileManager.contentsOfDirectory(
                    at: url,
                    includingPropertiesForKeys: nil,
                    options: []
                )

                var childItems: [DiskItem] = []
                let parentFolderName = url.lastPathComponent
                let retainsFileChild = includeFiles || parentFolderName == "Preferences" || parentFolderName == "Logs"

                for itemURL in contents {
                    try autoreleasepool {
                        try Task.checkCancellation()

                        do {
                            guard try deviceIdentifier(itemURL) == rootDevice else { return }
                            let childItem = try scanDirectoryRecursive(
                                at: itemURL,
                                currentDepth: currentDepth + 1,
                                maxDepth: maxDepth,
                                hotspotMaxDepth: hotspotMaxDepth,
                                hotspotMinSize: hotspotMinSize,
                                includeFiles: includeFiles,
                                measurement: measurement,
                                ignoreVanishedFiles: ignoreVanishedFiles,
                                hasFullDiskAccess: hasFullDiskAccess,
                                fileManager: fileManager,
                                rootDevice: rootDevice, deviceIdentifier: deviceIdentifier,
                                skippedPaths: &skippedPaths
                            )
                            totalSize += childItem.size
                            if (childItem.isDirectory || retainsFileChild) &&
                                (currentDepth < maxDepth || (childItem.isDirectory && childItem.size >= hotspotMinSize)) {
                                childItems.append(childItem)
                            }
                        } catch is CancellationError {
                            throw CancellationError()
                        } catch {
                            if ignoreVanishedFiles && Self.isNoSuchFileError(error) {
                                Logger.shared.debug("忽略扫描期间已消失的项目: \(itemURL.path)")
                                return
                            }
                            if Self.isExpectedUnreadablePath(itemURL.path, error: error, hasFullDiskAccess: hasFullDiskAccess) {
                                Logger.shared.debug("忽略非当前用户或系统受保护目录: \(itemURL.path)")
                                return
                            }
                            Logger.shared.warning("跳过无法访问的项目: \(itemURL.path) - \(error.localizedDescription)")
                            skippedPaths.append(itemURL.path)
                            return
                        }
                    }
                }

                if currentDepth < maxDepth || !childItems.isEmpty {
                    children = childItems.sorted { $0.size > $1.size }
                }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                if currentDepth > 0 {
                    throw error
                }
                // 处理权限错误，记录但不中断扫描
                Logger.shared.warning("无法访问目录: \(url.path) - \(error.localizedDescription)")
                throw DiskHogError.permissionDenied(path: url.path)
            }
        } else if !isDirectory {
            // 文件大小
            totalSize = measurement == .allocated ? try allocatedFileSize(at: url) : (attributes[.size] as? Int64 ?? 0)
        } else {
            // 达到最大深度，计算目录总大小
            do {
                totalSize = try calculateDirectorySize(
                    at: url,
                    measurement: measurement,
                    ignoreVanishedFiles: ignoreVanishedFiles,
                    hasFullDiskAccess: hasFullDiskAccess,
                    fileManager: fileManager,
                    rootDevice: rootDevice,
                    deviceIdentifier: deviceIdentifier,
                    skippedPaths: &skippedPaths
                )
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                if !(ignoreVanishedFiles && Self.isNoSuchFileError(error)),
                   !Self.isExpectedUnreadablePath(url.path, error: error, hasFullDiskAccess: hasFullDiskAccess) {
                    Logger.shared.warning("无法计算目录大小: \(url.path)")
                    skippedPaths.append(url.path)
                }
                totalSize = 0
            }
        }

        return DiskItem(
            name: url.lastPathComponent,
            path: url,
            size: totalSize,
            isDirectory: isDirectory,
            children: children,
            lastModified: modificationDate
        )
    }

    /// 计算目录的总大小
    /// - Parameter url: 目录 URL
    /// - Returns: 目录总大小（字节）
    func calculateDirectorySize(at url: URL) throws -> Int64 {
        var skippedPaths: [String] = []
        return try Self.calculateDirectorySize(
            at: url,
            measurement: measurement,
            ignoreVanishedFiles: ignoreVanishedFiles,
            hasFullDiskAccess: hasFullDiskAccessProvider(),
            fileManager: fileManager,
            rootDevice: deviceIdentifier(url),
            deviceIdentifier: deviceIdentifier,
            skippedPaths: &skippedPaths
        )
    }

    /// 计算目录的总大小
    private nonisolated static func calculateDirectorySize(
        at url: URL,
        measurement: DiskSizeMeasurement,
        ignoreVanishedFiles: Bool,
        hasFullDiskAccess: Bool,
        fileManager: FileManager,
        rootDevice: dev_t,
        deviceIdentifier: @Sendable (URL) throws -> dev_t,
        skippedPaths: inout [String]
    ) throws -> Int64 {
        var totalSize: Int64 = 0
        var enumerationFailures: [String] = []
        defer { skippedPaths.append(contentsOf: enumerationFailures) }

        guard let enumerator = fileManager.enumerator(
            at: url,
            includingPropertiesForKeys: measurement == .allocated ? nil : [.fileSizeKey, .isDirectoryKey],
            options: [],
            errorHandler: { failedURL, error in
                if ignoreVanishedFiles && Self.isNoSuchFileError(error) {
                    return !Task.isCancelled
                }
                if !Self.isExpectedUnreadablePath(failedURL.path, error: error, hasFullDiskAccess: hasFullDiskAccess) {
                    Logger.shared.warning("无法遍历目录: \(failedURL.path) - \(error.localizedDescription)")
                    enumerationFailures.append(failedURL.path)
                }
                return !Task.isCancelled
            }
        ) else {
            Logger.shared.warning("无法创建目录枚举器: \(url.path)")
            throw DiskHogError.permissionDenied(path: url.path)
        }

        var reachedEnd = false
        while !reachedEnd {
            try autoreleasepool {
                for _ in 0..<256 {
                    guard let nextObject = enumerator.nextObject() else {
                        reachedEnd = true
                        return
                    }
                    guard let fileURL = nextObject as? URL else { continue }
                    try Task.checkCancellation()

                    do {
                        guard try deviceIdentifier(fileURL) == rootDevice else {
                            enumerator.skipDescendants()
                            continue
                        }
                        if measurement == .allocated {
                            totalSize += try allocatedFileSize(at: fileURL)
                        } else {
                            let resourceValues = try fileURL.resourceValues(forKeys: [.fileSizeKey, .isDirectoryKey])
                            if let isDirectory = resourceValues.isDirectory, !isDirectory {
                                totalSize += Int64(resourceValues.fileSize ?? 0)
                            }
                        }
                    } catch {
                        if ignoreVanishedFiles && Self.isNoSuchFileError(error) {
                            continue
                        }
                        if !Self.isExpectedUnreadablePath(fileURL.path, error: error, hasFullDiskAccess: hasFullDiskAccess) {
                            Logger.shared.debug("跳过文件: \(fileURL.path) - \(error.localizedDescription)")
                            skippedPaths.append(fileURL.path)
                        }
                        continue
                    }
                }
            }
        }

        try Task.checkCancellation()
        return totalSize
    }

    nonisolated static func processHasLiveFullDiskAccess(
        fileManager: FileManager = FileManager(),
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> Bool {
        let userTCC = homeDirectory
            .appendingPathComponent("Library")
            .appendingPathComponent("Application Support")
            .appendingPathComponent("com.apple.TCC")
            .appendingPathComponent("TCC.db")
            .path
        if fileManager.isReadableFile(atPath: userTCC) {
            return true
        }
        return fileManager.isReadableFile(atPath: "/Library/Application Support/com.apple.TCC/TCC.db")
    }

    nonisolated static func underlyingPOSIXCode(from error: Error) -> Int32? {
        var current: NSError? = error as NSError
        var depth = 0
        while let nsError = current, depth < 8 {
            if nsError.domain == NSPOSIXErrorDomain {
                return Int32(nsError.code)
            }
            current = nsError.userInfo[NSUnderlyingErrorKey] as? NSError
            depth += 1
        }
        return nil
    }

    nonisolated static func isNoSuchFileError(_ error: Error) -> Bool {
        if let hogError = error as? DiskHogError, case .invalidPath = hogError {
            return true
        }
        if let cocoa = error as? CocoaError,
           cocoa.code == .fileReadNoSuchFile || cocoa.code == .fileNoSuchFile {
            return true
        }
        let nsError = error as NSError
        if nsError.domain == NSCocoaErrorDomain &&
            (nsError.code == NSFileReadNoSuchFileError || nsError.code == NSFileNoSuchFileError) {
            return true
        }
        return underlyingPOSIXCode(from: error) == ENOENT
    }

    nonisolated static func isExpectedUnreadablePath(
        _ path: String,
        error: Error? = nil,
        hasFullDiskAccess: Bool = false,
        currentUID: uid_t = Darwin.geteuid(),
        currentGroups: Set<gid_t> = currentProcessGroups()
    ) -> Bool {
        if isExpectedUnreadableSystemOrOtherUserPath(path, currentUID: currentUID, currentGroups: currentGroups) {
            return true
        }
        if isExpectedUnreadableEmptyOwnerDirectory(path, currentUID: currentUID) {
            return true
        }
        guard let posix = error.flatMap(underlyingPOSIXCode(from:)) else {
            return false
        }
        // When live Full Disk Access is active, TCC-protected folders are already readable;
        // remaining EPERM is an OS DataVault / SIP storage restriction (e.g. /Library/Trial).
        if posix == EPERM && hasFullDiskAccess {
            return true
        }
        // Non-owner items blocked by ACLs despite world/group mode bits fail with EACCES.
        if posix == EACCES {
            var metadata = stat()
            if path.withCString({ Darwin.lstat($0, &metadata) }) == 0, metadata.st_uid != currentUID {
                return true
            }
        }
        return false
    }

    nonisolated static func directoryEntryCount(at path: String) -> UInt32? {
        var alist = attrlist(
            bitmapcount: UInt16(ATTR_BIT_MAP_COUNT),
            reserved: 0,
            commonattr: attrgroup_t(ATTR_CMN_RETURNED_ATTRS),
            volattr: 0,
            dirattr: attrgroup_t(ATTR_DIR_ENTRYCOUNT),
            fileattr: 0,
            forkattr: 0
        )
        struct DirEntryCountBuffer {
            var length: UInt32 = 0
            var returned = attribute_set_t()
            var count: UInt32 = 0
        }
        var buffer = DirEntryCountBuffer()
        let rc = path.withCString {
            Darwin.getattrlist($0, &alist, &buffer, MemoryLayout<DirEntryCountBuffer>.size, UInt32(FSOPT_NOFOLLOW))
        }
        guard rc == 0,
              Int(buffer.length) >= MemoryLayout<DirEntryCountBuffer>.size,
              (buffer.returned.dirattr & attrgroup_t(ATTR_DIR_ENTRYCOUNT)) != 0 else {
            return nil
        }
        return buffer.count
    }

    /// Identifies empty current-user directories whose own owner mode bits deny read/search
    /// (for example, `0000` sandbox cache placeholders created by Chromium/Electron helpers).
    /// Only directories provably containing 0 entries are ignored; non-empty unreadable
    /// directories remain partial-scan failures.
    nonisolated static func isExpectedUnreadableEmptyOwnerDirectory(
        _ path: String,
        currentUID: uid_t = Darwin.geteuid()
    ) -> Bool {
        guard currentUID != 0 else { return false }
        var metadata = stat()
        guard path.withCString({ Darwin.lstat($0, &metadata) }) == 0,
              metadata.st_uid == currentUID,
              (metadata.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR) else {
            return false
        }
        let requiredOwner = mode_t(S_IRUSR | S_IXUSR)
        guard (metadata.st_mode & requiredOwner) != requiredOwner else {
            return false
        }
        return directoryEntryCount(at: path) == 0
    }

    nonisolated static func currentProcessGroups() -> Set<gid_t> {
        var result: Set<gid_t> = [Darwin.getegid()]
        let count = Darwin.getgroups(0, nil)
        if count > 0 {
            var groups = [gid_t](repeating: 0, count: Int(count))
            let actual = Darwin.getgroups(count, &groups)
            if actual > 0 {
                result.formUnion(groups.prefix(Int(actual)))
            }
        }
        return result
    }

    /// Identifies directories/files that a non-root user process is prevented from reading by OS design:
    /// 1. Kernel DataVaults where `lstat` on an enumerated child fails with `EPERM`.
    /// 2. Items owned by another UID (`root`, system daemon, or another user) whose POSIX mode bits
    ///    do not grant read (and search for directories) to the current process's effective UID/groups.
    /// Current-user items (`st_uid == currentUID`) and world-readable TCC paths (`0755 root`) return `false`.
    nonisolated static func isExpectedUnreadableSystemOrOtherUserPath(
        _ path: String,
        currentUID: uid_t = Darwin.geteuid(),
        currentGroups: Set<gid_t> = currentProcessGroups()
    ) -> Bool {
        var metadata = stat()
        let result = path.withCString { Darwin.lstat($0, &metadata) }
        if result != 0 {
            return errno == EPERM
        }
        guard metadata.st_uid != currentUID else {
            return false
        }
        let mode = metadata.st_mode
        let isDir = (mode & mode_t(S_IFMT)) == mode_t(S_IFDIR)
        let requiredOther: mode_t = isDir ? mode_t(S_IROTH | S_IXOTH) : mode_t(S_IROTH)
        let requiredGroup: mode_t = isDir ? mode_t(S_IRGRP | S_IXGRP) : mode_t(S_IRGRP)
        if currentGroups.contains(metadata.st_gid) {
            return (mode & requiredGroup) != requiredGroup
        }
        return (mode & requiredOther) != requiredOther
    }

    nonisolated static func fileSystemDevice(at url: URL) throws -> dev_t {
        var metadata = stat()
        let result = url.path.withCString { Darwin.lstat($0, &metadata) }
        guard result == 0 else {
            if errno == ENOENT { throw DiskHogError.invalidPath }
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }
        return metadata.st_dev
    }

    /// lstat does not follow symbolic links. st_blocks is measured in 512-byte units,
    /// unlike logical st_size, so sparse VM disks and compressed files are not inflated.
    /// Directory metadata and shared/clone-block reconciliation are not attributed here.
    private nonisolated static func allocatedFileSize(at url: URL) throws -> Int64 {
        var metadata = stat()
        let result = url.path.withCString { Darwin.lstat($0, &metadata) }
        guard result == 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
        if (metadata.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR) { return 0 }
        return Int64(metadata.st_blocks) * 512
    }

    /// 获取用户主目录的顶级项目列表
    /// - Returns: 顶级文件和目录 URL 数组
    func getTopLevelItems() -> [URL] {
        do {
            let contents = try fileManager.contentsOfDirectory(
                at: homeDirectory,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: []
            )

            Logger.shared.info("找到 \(contents.count) 个顶级项目")
            return contents.sorted { $0.lastPathComponent < $1.lastPathComponent }
        } catch {
            Logger.shared.error("无法读取主目录: \(error.localizedDescription)")
            return []
        }
    }

    /// 获取用户主目录的顶级目录列表
    /// - Returns: 顶级目录 URL 数组
    func getTopLevelDirectories() -> [URL] {
        getTopLevelItems().filter { url in
            guard let resourceValues = try? url.resourceValues(forKeys: [.isDirectoryKey]),
                  let isDirectory = resourceValues.isDirectory else {
                return false
            }
            return isDirectory
        }
    }
}
