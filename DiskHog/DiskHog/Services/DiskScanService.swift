//
//  DiskScanService.swift
//  DiskHog
//
//  Created on 2025-11-18.
//

import Foundation
import Combine

@MainActor
protocol DiskScanning: AnyObject {
    func scanDirectory(at url: URL, maxDepth: Int, useCache: Bool) async throws -> DiskItem
    func scanDirectoryWithReport(at url: URL, maxDepth: Int, useCache: Bool) async throws -> DiskScanReport
    func clearCache()
    func clearCache(for url: URL)
    func getTopLevelItems() -> [URL]
    func getTopLevelDirectories() -> [URL]
}

extension DiskScanning {
    func scanDirectory(at url: URL, maxDepth: Int = 5, useCache: Bool = true) async throws -> DiskItem {
        try await scanDirectory(at: url, maxDepth: maxDepth, useCache: useCache)
    }

    func scanDirectoryWithReport(at url: URL, maxDepth: Int = 5, useCache: Bool = true) async throws -> DiskScanReport {
        let item = try await scanDirectory(at: url, maxDepth: maxDepth, useCache: useCache)
        return DiskScanReport(item: item)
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
        Logger.shared.info("开始扫描目录: \(url.path)")

        // 检查缓存
        if useCache, let cachedResult = scanCache[url], cachedResult.isValid(validityDuration: cacheValidityDuration) {
            Logger.shared.info("使用缓存结果: \(url.path)")
            return cachedResult.report
        }

        isScanning = true
        scanProgress = 0.0

        defer {
            isScanning = false
            scanProgress = 1.0
        }

        // 验证路径是否存在
        guard FileManager.default.fileExists(atPath: url.path) else {
            Logger.shared.error("路径不存在: \(url.path)")
            throw DiskHogError.invalidPath
        }

        do {
            try Task.checkCancellation()
            let result = try await Self.performScan(at: url, maxDepth: maxDepth)

            // 缓存结果
            scanCache[url] = CachedScanResult(report: result, timestamp: Date())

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
    private nonisolated static func performScan(at url: URL, maxDepth: Int) async throws -> DiskScanReport {
        let scanTask = Task.detached(priority: .userInitiated) {
            var skippedPaths: [String] = []
            let item = try scanDirectoryRecursive(
                at: url,
                currentDepth: 0,
                maxDepth: maxDepth,
                fileManager: .default,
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
        fileManager: FileManager,
        skippedPaths: inout [String]
    ) throws -> DiskItem {
        try Task.checkCancellation()

        // 获取文件属性
        let attributes: [FileAttributeKey: Any]
        do {
            attributes = try fileManager.attributesOfItem(atPath: url.path)
        } catch {
            Logger.shared.warning("无法获取文件属性: \(url.path) - \(error.localizedDescription)")
            throw DiskHogError.permissionDenied(path: url.path)
        }

        let modificationDate = attributes[.modificationDate] as? Date ?? Date()
        let isDirectory = (attributes[.type] as? FileAttributeType) == .typeDirectory

        var children: [DiskItem]? = nil
        var totalSize: Int64 = 0

        if isDirectory && currentDepth < maxDepth {
            // 扫描子目录
            do {
                let contents = try fileManager.contentsOfDirectory(
                    at: url,
                    includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey],
                    options: []
                )

                var childItems: [DiskItem] = []

                for itemURL in contents {
                    try Task.checkCancellation()

                    do {
                        let childItem = try scanDirectoryRecursive(
                            at: itemURL,
                            currentDepth: currentDepth + 1,
                            maxDepth: maxDepth,
                            fileManager: fileManager,
                            skippedPaths: &skippedPaths
                        )
                        childItems.append(childItem)
                        totalSize += childItem.size
                    } catch is CancellationError {
                        throw CancellationError()
                    } catch let error as DiskHogError {
                        // 跳过权限被拒绝的文件/目录
                        if case .permissionDenied = error {
                            Logger.shared.debug("跳过无权限访问的项目: \(itemURL.path)")
                            skippedPaths.append(itemURL.path)
                            continue
                        }
                        throw error
                    } catch {
                        Logger.shared.warning("跳过无法访问的项目: \(itemURL.path) - \(error.localizedDescription)")
                        skippedPaths.append(itemURL.path)
                        continue
                    }
                }

                children = childItems.sorted { $0.size > $1.size }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                // 处理权限错误，记录但不中断扫描
                Logger.shared.warning("无法访问目录: \(url.path) - \(error.localizedDescription)")
                throw DiskHogError.permissionDenied(path: url.path)
            }
        } else if !isDirectory {
            // 文件大小
            totalSize = attributes[.size] as? Int64 ?? 0
        } else {
            // 达到最大深度，计算目录总大小
            do {
                totalSize = try calculateDirectorySize(at: url, fileManager: fileManager, skippedPaths: &skippedPaths)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                Logger.shared.warning("无法计算目录大小: \(url.path)")
                skippedPaths.append(url.path)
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
    nonisolated func calculateDirectorySize(at url: URL) throws -> Int64 {
        var skippedPaths: [String] = []
        return try Self.calculateDirectorySize(at: url, fileManager: .default, skippedPaths: &skippedPaths)
    }

    /// 计算目录的总大小
    private nonisolated static func calculateDirectorySize(
        at url: URL,
        fileManager: FileManager,
        skippedPaths: inout [String]
    ) throws -> Int64 {
        var totalSize: Int64 = 0

        guard let enumerator = fileManager.enumerator(
            at: url,
            includingPropertiesForKeys: [.fileSizeKey, .isDirectoryKey],
            options: []
        ) else {
            Logger.shared.warning("无法创建目录枚举器: \(url.path)")
            throw DiskHogError.permissionDenied(path: url.path)
        }

        for case let fileURL as URL in enumerator {
            try Task.checkCancellation()

            do {
                let resourceValues = try fileURL.resourceValues(forKeys: [.fileSizeKey, .isDirectoryKey])

                // 只计算文件大小，不计算目录本身
                if let isDirectory = resourceValues.isDirectory, !isDirectory {
                    totalSize += Int64(resourceValues.fileSize ?? 0)
                }
            } catch {
                // 跳过无法访问的文件
                Logger.shared.debug("跳过文件: \(fileURL.path) - \(error.localizedDescription)")
                skippedPaths.append(fileURL.path)
                continue
            }
        }

        return totalSize
    }

    /// 获取用户主目录的顶级项目列表
    /// - Returns: 顶级文件和目录 URL 数组
    nonisolated func getTopLevelItems() -> [URL] {
        let fileManager = FileManager.default
        let homeDirectory = fileManager.homeDirectoryForCurrentUser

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
    nonisolated func getTopLevelDirectories() -> [URL] {
        getTopLevelItems().filter { url in
            guard let resourceValues = try? url.resourceValues(forKeys: [.isDirectoryKey]),
                  let isDirectory = resourceValues.isDirectory else {
                return false
            }
            return isDirectory
        }
    }
}
