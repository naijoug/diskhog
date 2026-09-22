//
//  SnapshotScheduler.swift
//  DiskHog
//
//  Created on 2025-11-18.
//

import Foundation

/// 负责管理每日快照的自动创建和清理
@MainActor
class SnapshotScheduler: ObservableObject {

    // MARK: - Properties

    private let storageService: any SnapshotStoring
    private let scanService: any DiskScanning
    private let permissionManager: any PermissionManaging
    private var timer: Timer?
    private var hasStarted = false
    private(set) var snapshotTask: Task<Void, Never>?
    private var snapshotTaskID: UUID?

    /// 检查间隔（秒）- 每小时检查一次
    private let checkInterval: TimeInterval = 3600

    // MARK: - Initialization

    init(
        storageService: any SnapshotStoring,
        scanService: any DiskScanning,
        permissionManager: any PermissionManaging = PermissionManager.shared
    ) {
        self.storageService = storageService
        self.scanService = scanService
        self.permissionManager = permissionManager
    }

    // MARK: - Public Methods

    /// 启动快照调度器
    func start(createImmediately: Bool = false) {
        guard !hasStarted else {
            Logger.shared.debug("快照调度器已启动，跳过重复启动")
            return
        }

        hasStarted = true
        Logger.shared.info("快照调度器已启动")

        if createImmediately {
            checkNow()
        }

        // 设置定时器，每小时检查一次
        timer = Timer.scheduledTimer(
            withTimeInterval: checkInterval,
            repeats: true
        ) { [weak self] _ in
            Task { @MainActor in
                self?.checkNow()
            }
        }
    }

    /// 停止快照调度器
    func stop() {
        timer?.invalidate()
        timer = nil
        hasStarted = false
        snapshotTask?.cancel()
        snapshotTask = nil
        snapshotTaskID = nil
    }

    /// 合并同一轮中的检查请求，避免慢速扫描与下一次定时检查重叠。
    func checkNow() {
        guard hasStarted, snapshotTask == nil else { return }
        let taskID = UUID()
        snapshotTaskID = taskID
        snapshotTask = Task { [weak self] in
            guard let self else { return }
            defer {
                // 停止再启动后，旧任务不能清除新任务的引用。
                if self.snapshotTaskID == taskID {
                    self.snapshotTask = nil
                    self.snapshotTaskID = nil
                }
            }
            await self.checkAndCreateSnapshot()
        }
    }

    // MARK: - Private Methods

    /// 检查是否需要创建今日快照，如果需要则创建
    private func checkAndCreateSnapshot() async {
        guard !Task.isCancelled, permissionManager.hasFullDiskAccess() else {
            Logger.shared.info("未检测到完全磁盘访问权限，跳过每日快照")
            return
        }

        do {
            guard try shouldCreateSnapshot() else {
                Logger.shared.info("今日快照已存在，跳过创建")
                return
            }
            Logger.shared.info("开始创建每日快照")
            // 在后台线程执行扫描
            let snapshot = try await createDailySnapshot()
            try Task.checkCancellation()
            // 前台扫描可能已在等待期间写入今日快照，权限也可能被撤销。
            guard permissionManager.hasFullDiskAccess(), try shouldCreateSnapshot() else { return }

            // 保存快照
            try storageService.saveSnapshot(snapshot)
            Logger.shared.info("每日快照创建成功")

            // 清理旧快照（保留 90 天）
            try storageService.deleteOldSnapshots(olderThan: 90)
            Logger.shared.info("旧快照清理完成")

        } catch is CancellationError {
            Logger.shared.info("每日快照扫描已取消")
        } catch {
            Logger.shared.error("创建每日快照失败: \(error.localizedDescription)")
        }
    }

    /// 检查是否需要创建今日快照
    /// - Returns: 如果今日还没有快照则返回 true
    private func shouldCreateSnapshot() throws -> Bool {
        !((try storageService.loadSnapshots()).contains {
            Calendar.current.isDateInToday($0.date)
        })
    }

    /// 创建每日快照
    /// - Returns: 新创建的磁盘快照
    private func createDailySnapshot() async throws -> DiskSnapshot {
        // 获取磁盘信息
        let fileManager = FileManager.default
        let homeDirectory = fileManager.homeDirectoryForCurrentUser

        // 获取磁盘总大小和可用空间
        let attributes = try fileManager.attributesOfFileSystem(forPath: homeDirectory.path)
        let totalSize = attributes[.systemSize] as? Int64 ?? 0
        let freeSize = attributes[.systemFreeSize] as? Int64 ?? 0

        // 扫描顶级项目
        let topLevelItems = scanService.getTopLevelItems()
        var allItems: [DiskItem] = []
        var skippedPaths: [String] = []
        var failedItems: [String] = []

        // 扫描每个顶级项目（目录限制深度为 3 以提高性能）
        for itemURL in topLevelItems {
            do {
                try Task.checkCancellation()
                let report = try await scanService.scanDirectoryWithReport(
                    at: itemURL,
                    maxDepth: 3,
                    useCache: true
                )
                allItems.append(report.item)
                skippedPaths.append(contentsOf: report.skippedPaths)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                Logger.shared.warning("扫描项目失败 \(itemURL.path): \(error.localizedDescription)")
                failedItems.append(itemURL.lastPathComponent)
                continue
            }
        }

        try Task.checkCancellation()
        guard !allItems.isEmpty else {
            throw DiskHogError.scanFailed(reason: "每日快照扫描没有获得任何可用项目")
        }

        guard failedItems.isEmpty && skippedPaths.isEmpty else {
            throw DiskHogError.scanFailed(
                reason: "每日快照扫描不完整，失败项目 \(failedItems.count) 个，跳过项目 \(skippedPaths.count) 个"
            )
        }

        // 按大小排序并取前 20 个
        let topItems = Array(allItems.sorted { $0.size > $1.size }.prefix(20))

        // 创建快照
        return DiskSnapshot(
            date: Date(),
            totalSize: totalSize,
            availableSize: freeSize,
            topItems: topItems
        )
    }
}
