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
    
    private let storageService: StorageService
    private let scanService: any DiskScanning
    private var timer: Timer?
    private var hasStarted = false
    
    /// 检查间隔（秒）- 每小时检查一次
    private let checkInterval: TimeInterval = 3600
    
    // MARK: - Initialization
    
    init(storageService: StorageService, scanService: any DiskScanning) {
        self.storageService = storageService
        self.scanService = scanService
    }
    
    // MARK: - Public Methods
    
    /// 启动快照调度器
    func start() {
        guard !hasStarted else {
            Logger.shared.debug("快照调度器已启动，跳过重复启动")
            return
        }
        
        hasStarted = true
        
        // 立即检查是否需要创建快照
        Task {
            await checkAndCreateSnapshot()
        }
        
        // 设置定时器，每小时检查一次
        timer = Timer.scheduledTimer(
            withTimeInterval: checkInterval,
            repeats: true
        ) { [weak self] _ in
            Task { @MainActor in
                await self?.checkAndCreateSnapshot()
            }
        }
    }
    
    /// 停止快照调度器
    func stop() {
        timer?.invalidate()
        timer = nil
        hasStarted = false
    }
    
    // MARK: - Private Methods
    
    /// 检查是否需要创建今日快照，如果需要则创建
    private func checkAndCreateSnapshot() async {
        // 检查是否需要创建今日快照
        guard shouldCreateSnapshot() else {
            Logger.shared.info("今日快照已存在，跳过创建")
            return
        }
        
        Logger.shared.info("开始创建每日快照")
        
        do {
            // 在后台线程执行扫描
            let snapshot = try await createDailySnapshot()
            
            // 保存快照
            try storageService.saveSnapshot(snapshot)
            Logger.shared.info("每日快照创建成功")
            
            // 清理旧快照（保留 90 天）
            try storageService.deleteOldSnapshots(olderThan: 90)
            Logger.shared.info("旧快照清理完成")
            
        } catch {
            Logger.shared.error("创建每日快照失败: \(error.localizedDescription)")
        }
    }
    
    /// 检查是否需要创建今日快照
    /// - Returns: 如果今日还没有快照则返回 true
    private func shouldCreateSnapshot() -> Bool {
        guard let latestSnapshot = storageService.getLatestSnapshot() else {
            // 没有任何快照，需要创建
            return true
        }
        
        // 检查最新快照是否是今天创建的
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let snapshotDay = calendar.startOfDay(for: latestSnapshot.date)
        
        return today > snapshotDay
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
        
        // 扫描顶级目录
        let topDirectories = scanService.getTopLevelDirectories()
        var allItems: [DiskItem] = []
        
        // 扫描每个顶级目录（限制深度为 3 以提高性能）
        for directory in topDirectories {
            do {
                let item = try await scanService.scanDirectory(at: directory, maxDepth: 3)
                allItems.append(item)
            } catch {
                Logger.shared.warning("扫描目录失败 \(directory.path): \(error.localizedDescription)")
                continue
            }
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
