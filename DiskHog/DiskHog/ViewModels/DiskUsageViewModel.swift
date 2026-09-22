//
//  DiskUsageViewModel.swift
//  DiskHog
//
//  Created on 2025-11-18.
//

import Foundation
import SwiftUI

/// 磁盘占用视图的 ViewModel，管理磁盘扫描和导航状态
@MainActor
class DiskUsageViewModel: ObservableObject {

    // MARK: - Published Properties

    /// 根级别的磁盘项目列表
    @Published var rootItems: [DiskItem] = []

    /// 当前导航路径（用于面包屑导航）
    @Published var currentPath: [DiskItem] = []

    /// 是否正在加载
    @Published var isLoading: Bool = false

    /// 扫描进度（0.0 到 1.0）
    @Published var scanProgress: Double = 0.0

    /// 错误消息
    @Published var errorMessage: String?

    /// 扫描完成但结果不完整时展示的警告
    @Published var warningMessage: String?

    // MARK: - Dependencies

    /// 磁盘扫描服务
    private let scanService: any DiskScanning

    /// 存储服务
    private let storageService: any SnapshotStoring

    /// 当前正在执行的扫描任务
    private var activeScanTask: Task<Void, Never>?

    private enum ScanOperation {
        case root
        case refresh
        case navigate(DiskItem)
    }

    // MARK: - Private Properties

    /// 当前显示的项目列表
    private var currentItems: [DiskItem] {
        if let lastItem = currentPath.last {
            return lastItem.children ?? []
        }
        return rootItems
    }

    // MARK: - Initialization

    /// 初始化 ViewModel
    /// - Parameters:
    ///   - scanService: 磁盘扫描服务实例
    ///   - storageService: 存储服务实例
    init(scanService: any DiskScanning, storageService: any SnapshotStoring) {
        self.scanService = scanService
        self.storageService = storageService
    }

    deinit {
        activeScanTask?.cancel()
    }

    // MARK: - Public Methods

    /// 启动磁盘扫描
    func startScan() async {
        await runScan(.root)
    }

    private func scanRoot() async {
        Logger.shared.info("启动磁盘扫描")

        do {
            try Task.checkCancellation()
            // 获取用户主目录的顶级项目
            let topLevelItems = scanService.getTopLevelItems()

            guard !topLevelItems.isEmpty else {
                Logger.shared.warning("没有找到可扫描的项目")
                errorMessage = "没有找到可扫描的项目"
                return
            }

            var scannedItems: [DiskItem] = []
            var failedItems: [String] = []
            var skippedPaths: [String] = []

            // 扫描每个顶级项目
            for (index, itemURL) in topLevelItems.enumerated() {
                try Task.checkCancellation()

                do {
                    let report = try await scanService.scanDirectoryWithReport(
                        at: itemURL,
                        maxDepth: 5,
                        useCache: true
                    )
                    scannedItems.append(report.item)
                    skippedPaths.append(contentsOf: report.skippedPaths)

                    // 更新整体进度
                    scanProgress = Double(index + 1) / Double(topLevelItems.count)
                } catch is CancellationError {
                    throw CancellationError()
                } catch let error as DiskHogError {
                    Logger.shared.warning("扫描项目失败 \(itemURL.path): \(error.localizedDescription)")
                    failedItems.append(itemURL.lastPathComponent)
                } catch {
                    Logger.shared.error("扫描项目失败 \(itemURL.path): \(error.localizedDescription)")
                    failedItems.append(itemURL.lastPathComponent)
                }
            }

            try Task.checkCancellation()
            // 按大小降序排列
            rootItems = scannedItems.sorted { $0.size > $1.size }

            // 如果有失败的目录，显示警告
            if !failedItems.isEmpty && scannedItems.isEmpty {
                errorMessage = "无法扫描任何项目。请检查权限设置。"
                Logger.shared.error("所有项目扫描失败")
            } else if !failedItems.isEmpty || !skippedPaths.isEmpty {
                warningMessage = scanWarningText(
                    failedItems: failedItems,
                    skippedPaths: skippedPaths
                )
                Logger.shared.warning("扫描结果不完整，失败项目: \(failedItems.joined(separator: ", ")), 跳过项目数: \(skippedPaths.count)")
            }

            // 仅完整扫描才写入历史快照，避免统计图基于不可信数据。
            if !scannedItems.isEmpty && failedItems.isEmpty && skippedPaths.isEmpty {
                createAndSaveSnapshot()
            } else if !scannedItems.isEmpty {
                Logger.shared.warning("跳过快照保存：扫描结果不完整")
            }

            scanProgress = 1.0
            Logger.shared.info("磁盘扫描完成")
        } catch is CancellationError {
            Logger.shared.info("磁盘扫描已取消")
            warningMessage = "扫描已取消"
            scanProgress = 0.0
        } catch let error as DiskHogError {
            Logger.shared.error("磁盘扫描失败: \(error.localizedDescription)")
            errorMessage = error.localizedDescription
        } catch {
            Logger.shared.error("磁盘扫描失败: \(error.localizedDescription)")
            errorMessage = "扫描失败: \(error.localizedDescription)"
        }
    }

    /// 以可取消的后台任务启动扫描。
    func startScanTask() {
        launchScan(.root)
    }

    /// 取消当前扫描。
    func cancelScan() {
        activeScanTask?.cancel()
    }

    /// 加载 UI 测试专用的确定性样例数据，避免测试触发真实磁盘扫描。
    func loadSampleDataForUITests() {
        let now = Date()
        rootItems = [
            DiskItem(
                name: "Documents",
                path: URL(fileURLWithPath: "/Users/Test/Documents"),
                size: 4_000_000_000,
                isDirectory: true,
                children: [
                    DiskItem(
                        name: "report.pdf",
                        path: URL(fileURLWithPath: "/Users/Test/Documents/report.pdf"),
                        size: 24_000_000,
                        isDirectory: false,
                        lastModified: now
                    )
                ],
                lastModified: now
            ),
            DiskItem(
                name: "Downloads",
                path: URL(fileURLWithPath: "/Users/Test/Downloads"),
                size: 2_500_000_000,
                isDirectory: true,
                children: [],
                lastModified: now
            )
        ]
        currentPath = []
        isLoading = false
        scanProgress = 1.0
        errorMessage = nil
        warningMessage = nil
    }

    /// 导航到指定的磁盘项目
    /// - Parameter item: 要导航到的磁盘项目
    func navigateToItem(_ item: DiskItem) {
        guard !isLoading else { return }
        guard item.isDirectory else {
            return // 只能导航到目录
        }

        guard currentPath.last?.path != item.path else {
            return
        }

        // 如果该项目还没有子项，需要扫描
        if item.children == nil {
            launchScan(.navigate(item))
        } else {
            // 直接导航
            currentPath.append(item)
        }
    }

    /// 返回上级目录
    func navigateBack() {
        guard !isLoading, !currentPath.isEmpty else {
            return
        }

        currentPath.removeLast()
    }

    /// 刷新当前目录的数据
    func refreshData() async {
        await runScan(.refresh)
    }

    private func refreshCurrentDirectory() async {
        Logger.shared.info("刷新数据")

        do {
            try Task.checkCancellation()
            if let currentItem = currentPath.last {
                // 清除当前目录的缓存以强制重新扫描
                scanService.clearCache(for: currentItem.path)

                // 刷新当前目录
                Logger.shared.info("刷新目录: \(currentItem.path.path)")
                let refreshedReport = try await scanService.scanDirectoryWithReport(
                    at: currentItem.path,
                    maxDepth: 5,
                    useCache: false
                )
                try Task.checkCancellation()

                updateNavigationTree(with: refreshedReport.item)
                updateWarning(for: refreshedReport)
                Logger.shared.info("目录刷新成功")
            } else {
                // 清除所有缓存并刷新根目录
                scanService.clearCache()
                await scanRoot()
            }
        } catch is CancellationError {
            Logger.shared.info("刷新已取消")
            warningMessage = "扫描已取消"
        } catch let error as DiskHogError {
            Logger.shared.error("刷新失败: \(error.localizedDescription)")
            errorMessage = error.localizedDescription
        } catch {
            Logger.shared.error("刷新失败: \(error.localizedDescription)")
            errorMessage = "刷新失败: \(error.localizedDescription)"
        }
    }

    // MARK: - Private Methods

    private func runScan(_ operation: ScanOperation) async {
        guard !Task.isCancelled, let task = launchScan(operation) else { return }
        await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
    }

    @discardableResult
    private func launchScan(_ operation: ScanOperation) -> Task<Void, Never>? {
        guard activeScanTask == nil else { return nil }
        isLoading = true
        errorMessage = nil
        warningMessage = nil
        scanProgress = 0

        let task = Task { [weak self] in
            guard let self else { return }
            defer {
                self.activeScanTask = nil
                self.isLoading = false
            }
            switch operation {
            case .root:
                await self.scanRoot()
            case .refresh:
                await self.refreshCurrentDirectory()
            case .navigate(let item):
                await self.scanAndNavigate(to: item)
            }
        }
        activeScanTask = task
        return task
    }

    /// 扫描并导航到指定项目
    /// - Parameter item: 要扫描和导航的项目
    private func scanAndNavigate(to item: DiskItem) async {
        Logger.shared.info("导航到目录: \(item.path.path)")

        do {
            try Task.checkCancellation()
            // 扫描该目录
            let report = try await scanService.scanDirectoryWithReport(
                at: item.path,
                maxDepth: 5,
                useCache: true
            )
            try Task.checkCancellation()

            // 更新项目并导航
            currentPath.append(report.item)
            updateNavigationTree(with: report.item)
            updateWarning(for: report)
            Logger.shared.info("导航成功")

        } catch is CancellationError {
            Logger.shared.info("目录扫描已取消")
            warningMessage = "扫描已取消"
        } catch let error as DiskHogError {
            Logger.shared.error("无法访问目录: \(error.localizedDescription)")
            errorMessage = error.localizedDescription
        } catch {
            Logger.shared.error("无法访问目录: \(error.localizedDescription)")
            errorMessage = "无法访问目录: \(error.localizedDescription)"
        }
    }

    private func updateWarning(for report: DiskScanReport) {
        guard !report.isComplete else {
            warningMessage = nil
            return
        }

        warningMessage = scanWarningText(failedItems: [], skippedPaths: report.skippedPaths)
    }

    private func updateNavigationTree(with item: DiskItem) {
        var updatedItem = item
        // 逐级更新父目录，返回再进入时保留本次扫描结果和新的合计大小。
        for index in currentPath.indices.reversed() {
            let ancestor = currentPath[index]
            if ancestor.path == updatedItem.path {
                currentPath[index] = updatedItem
            } else if var children = ancestor.children,
                      let childIndex = children.firstIndex(where: { $0.path == updatedItem.path }) {
                let sizeChange = updatedItem.size - children[childIndex].size
                children[childIndex] = updatedItem
                updatedItem = DiskItem(
                    id: ancestor.id,
                    name: ancestor.name,
                    path: ancestor.path,
                    size: ancestor.size + sizeChange,
                    isDirectory: ancestor.isDirectory,
                    children: children.sorted { $0.size > $1.size },
                    lastModified: ancestor.lastModified
                )
                currentPath[index] = updatedItem
            }
        }
        if let index = rootItems.firstIndex(where: { $0.path == updatedItem.path }) {
            rootItems[index] = updatedItem
            rootItems.sort { $0.size > $1.size }
        }
    }

    private func scanWarningText(failedItems: [String], skippedPaths: [String]) -> String {
        var parts: [String] = []
        if !failedItems.isEmpty {
            parts.append("\(failedItems.count) 个顶级项目扫描失败")
        }
        if !skippedPaths.isEmpty {
            parts.append("\(skippedPaths.count) 个项目无法访问")
        }

        return "扫描结果不完整：\(parts.joined(separator: "，"))。历史快照已跳过保存。"
    }

    /// 创建并保存当前磁盘状态的快照
    private func createAndSaveSnapshot() {
        Logger.shared.info("创建磁盘快照")

        do {
            // 计算总大小和可用空间
            let homeDirectory = FileManager.default.homeDirectoryForCurrentUser

            let resourceValues = try homeDirectory.resourceValues(forKeys: [
                .volumeTotalCapacityKey,
                .volumeAvailableCapacityKey
            ])

            let totalSize = Int64(resourceValues.volumeTotalCapacity ?? 0)
            let availableSize = Int64(resourceValues.volumeAvailableCapacity ?? 0)

            // 获取前 20 个最大项目
            let topItems = Array(rootItems.prefix(20))

            // 创建快照
            let snapshot = DiskSnapshot(
                date: Date(),
                totalSize: totalSize,
                availableSize: availableSize,
                topItems: topItems
            )

            // 保存快照
            try storageService.saveSnapshot(snapshot)
            Logger.shared.info("快照保存成功")

        } catch {
            Logger.shared.error("保存快照失败: \(error.localizedDescription)")
            warningMessage = "扫描已完成，但无法保存历史快照：\(error.localizedDescription)"
            return
        }

        do {
            try storageService.deleteOldSnapshots(olderThan: 90)
            Logger.shared.cleanOldLogs()
        } catch {
            Logger.shared.warning("清理旧快照失败: \(error.localizedDescription)")
            warningMessage = "历史快照已保存，但旧记录清理失败：\(error.localizedDescription)"
        }
    }
}
