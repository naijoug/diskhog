//
//  StatisticsViewModel.swift
//  DiskHog
//
//  Created on 2025-11-18.
//

import Foundation
import SwiftUI

/// 统计视图的 ViewModel，管理快照数据和图表展示
@MainActor
class StatisticsViewModel: ObservableObject {
    
    // MARK: - Chart Type Enum
    
    /// 图表类型枚举
    enum ChartType {
        case line
        case pie
    }
    
    // MARK: - Published Properties
    
    /// 所有磁盘快照
    @Published var snapshots: [DiskSnapshot] = []
    
    /// 当前选择的图表类型
    @Published var selectedChartType: ChartType = .line
    
    /// 折线图数据
    @Published var lineChartData: [ChartDataPoint] = []
    
    /// 饼图数据
    @Published var pieChartData: [ChartDataPoint] = []
    
    /// 是否正在加载
    @Published var isLoading: Bool = false
    
    /// 错误消息
    @Published var errorMessage: String?
    
    // MARK: - Dependencies
    
    /// 存储服务
    private let storageService: StorageService
    
    /// 图表数据服务
    private let chartService: ChartDataService
    
    // MARK: - Initialization
    
    /// 初始化 ViewModel
    /// - Parameters:
    ///   - storageService: 存储服务实例
    ///   - chartService: 图表数据服务实例
    init(storageService: StorageService, chartService: ChartDataService) {
        self.storageService = storageService
        self.chartService = chartService
    }
    
    // MARK: - Public Methods
    
    /// 加载统计数据并准备图表数据
    func loadStatistics() async {
        Logger.shared.info("加载统计数据")
        isLoading = true
        errorMessage = nil
        
        do {
            // 加载所有快照
            snapshots = try storageService.loadSnapshots()
            Logger.shared.info("加载了 \(snapshots.count) 个快照")
            
            // 准备折线图数据
            lineChartData = chartService.prepareLineChartData(from: snapshots)
            Logger.shared.info("准备了 \(lineChartData.count) 个折线图数据点")
            
            // 准备饼图数据（使用最新的快照）
            if let latestSnapshot = snapshots.first {
                pieChartData = chartService.preparePieChartData(from: latestSnapshot)
                Logger.shared.info("准备了 \(pieChartData.count) 个饼图数据点")
            } else {
                pieChartData = []
                Logger.shared.warning("没有快照数据可用于饼图")
            }
            
        } catch let error as DiskHogError {
            Logger.shared.error("加载统计数据失败: \(error.localizedDescription)")
            errorMessage = error.localizedDescription
            snapshots = []
            lineChartData = []
            pieChartData = []
        } catch {
            Logger.shared.error("加载统计数据失败: \(error.localizedDescription)")
            errorMessage = "加载统计数据失败: \(error.localizedDescription)"
            snapshots = []
            lineChartData = []
            pieChartData = []
        }
        
        isLoading = false
    }
    
    /// 切换图表类型
    /// - Parameter type: 要切换到的图表类型
    func switchChartType(_ type: ChartType) {
        Logger.shared.info("切换图表类型: \(type == .line ? "折线图" : "饼图")")
        selectedChartType = type
    }
}
