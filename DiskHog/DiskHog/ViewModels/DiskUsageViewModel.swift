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
    
    // MARK: - Dependencies
    
    /// 磁盘扫描服务
    private let scanService: any DiskScanning
    
    /// 存储服务
    private let storageService: StorageService
    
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
    init(scanService: any DiskScanning, storageService: StorageService) {
        self.scanService = scanService
        self.storageService = storageService
    }
    
    // MARK: - Public Methods
    
    /// 启动磁盘扫描
    func startScan() async {
        Logger.shared.info("启动磁盘扫描")
        isLoading = true
        errorMessage = nil
        scanProgress = 0.0
        
        // 获取用户主目录的顶级目录
        let topLevelDirectories = scanService.getTopLevelDirectories()
        
        guard !topLevelDirectories.isEmpty else {
            Logger.shared.warning("没有找到可扫描的目录")
            errorMessage = "没有找到可扫描的目录"
            isLoading = false
            return
        }
        
        var scannedItems: [DiskItem] = []
        var failedDirectories: [String] = []
        
        // 扫描每个顶级目录
        for (index, directoryURL) in topLevelDirectories.enumerated() {
            do {
                let item = try await scanService.scanDirectory(at: directoryURL, maxDepth: 5)
                scannedItems.append(item)
                
                // 更新整体进度
                scanProgress = Double(index + 1) / Double(topLevelDirectories.count)
            } catch let error as DiskHogError {
                Logger.shared.warning("扫描目录失败 \(directoryURL.path): \(error.localizedDescription)")
                failedDirectories.append(directoryURL.lastPathComponent)
            } catch {
                Logger.shared.error("扫描目录失败 \(directoryURL.path): \(error.localizedDescription)")
                failedDirectories.append(directoryURL.lastPathComponent)
            }
        }
        
        // 按大小降序排列
        rootItems = scannedItems.sorted { $0.size > $1.size }
        
        // 如果有失败的目录，显示警告
        if !failedDirectories.isEmpty && scannedItems.isEmpty {
            errorMessage = "无法扫描任何目录。请检查权限设置。"
            Logger.shared.error("所有目录扫描失败")
        } else if !failedDirectories.isEmpty {
            Logger.shared.warning("部分目录扫描失败: \(failedDirectories.joined(separator: ", "))")
        }
        
        // 创建快照并保存
        if !scannedItems.isEmpty {
            await createAndSaveSnapshot()
        }
        
        isLoading = false
        scanProgress = 1.0
        Logger.shared.info("磁盘扫描完成")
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
    }
    
    /// 导航到指定的磁盘项目
    /// - Parameter item: 要导航到的磁盘项目
    func navigateToItem(_ item: DiskItem) {
        guard item.isDirectory else {
            return // 只能导航到目录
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
        
        do {
            if let currentItem = currentPath.last {
                // 清除当前目录的缓存以强制重新扫描
                scanService.clearCache(for: currentItem.path)
                
                // 刷新当前目录
                Logger.shared.info("刷新目录: \(currentItem.path.path)")
                let refreshedItem = try await scanService.scanDirectory(at: currentItem.path, maxDepth: 5, useCache: false)
                
                // 更新路径中的项目
                if let index = currentPath.firstIndex(where: { $0.id == currentItem.id }) {
                    currentPath[index] = refreshedItem
                }
                Logger.shared.info("目录刷新成功")
            } else {
                // 清除所有缓存并刷新根目录
                scanService.clearCache()
                await startScan()
            }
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
        
        do {
            // 扫描该目录
            let scannedItem = try await scanService.scanDirectory(at: item.path, maxDepth: 5)
            
            // 更新项目并导航
            currentPath.append(scannedItem)
            Logger.shared.info("导航成功")
            
        } catch let error as DiskHogError {
            Logger.shared.error("无法访问目录: \(error.localizedDescription)")
            errorMessage = error.localizedDescription
        } catch {
            Logger.shared.error("无法访问目录: \(error.localizedDescription)")
            errorMessage = "无法访问目录: \(error.localizedDescription)"
        }
        
        isLoading = false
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
