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
        Logger.shared.info("启动磁盘扫描")
        isLoading = true
        errorMessage = nil
        warningMessage = nil
        scanProgress = 0.0

        defer {
            isLoading = false
            activeScanTask = nil
        }

        do {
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
                await createAndSaveSnapshot()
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
        guard !isLoading else { return }

        activeScanTask = Task { [weak self] in
            await self?.startScan()
        }
    }

    /// 取消当前扫描。
    func cancelScan() {
        activeScanTask?.cancel()
        activeScanTask = nil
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
        guard item.isDirectory else {
            return // 只能导航到目录
        }

        guard currentPath.last?.id != item.id else {
            return
        }

        // 如果该项目还没有子项，需要扫描
        if item.children == nil {
            Task {
                await scanAndNavigate(to: item)
            }
        } else {
            // 直接导航
            currentPath.append(item)
        }
    }

    /// 返回上级目录
    func navigateBack() {
        guard !currentPath.isEmpty else {
            return
        }

        currentPath.removeLast()
    }

    /// 刷新当前目录的数据
    func refreshData() async {
        Logger.shared.info("刷新数据")
        isLoading = true
        errorMessage = nil
        warningMessage = nil

        do {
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

                // 更新路径中的项目
                if let index = currentPath.firstIndex(where: { $0.id == currentItem.id }) {
                    currentPath[index] = refreshedReport.item
                }
                updateWarning(for: refreshedReport)
                Logger.shared.info("目录刷新成功")
            } else {
                // 清除所有缓存并刷新根目录
                scanService.clearCache()
                await startScan()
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

        isLoading = false
    }

    // MARK: - Private Methods

    /// 扫描并导航到指定项目
    /// - Parameter item: 要扫描和导航的项目
    private func scanAndNavigate(to item: DiskItem) async {
        Logger.shared.info("导航到目录: \(item.path.path)")
        isLoading = true
        errorMessage = nil
        warningMessage = nil

        do {
            // 扫描该目录
            let report = try await scanService.scanDirectoryWithReport(
                at: item.path,
                maxDepth: 5,
                useCache: true
            )

            // 更新项目并导航
            currentPath.append(report.item)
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

        isLoading = false
    }

    private func updateWarning(for report: DiskScanReport) {
        guard !report.isComplete else {
            warningMessage = nil
            return
        }

        warningMessage = scanWarningText(failedItems: [], skippedPaths: report.skippedPaths)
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
    private func createAndSaveSnapshot() async {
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

            // 清理超过 90 天的旧快照
            try storageService.deleteOldSnapshots(olderThan: 90)

            // 清理旧日志文件
            Logger.shared.cleanOldLogs()

        } catch let error as DiskHogError {
            Logger.shared.error("保存快照失败: \(error.localizedDescription)")
            // 不设置 errorMessage，因为这是后台操作
        } catch {
            Logger.shared.error("保存快照失败: \(error.localizedDescription)")
            // 不设置 errorMessage，因为这是后台操作
        }
    }
}
