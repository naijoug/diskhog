//
//  ChartDataService.swift
//  DiskHog
//
//  Created on 2025-11-18.
//

import Foundation

/// 图表数据服务，负责处理图表数据的转换和准备
class ChartDataService {
    
    // MARK: - 文件分类枚举
    
    /// 文件分类类型
    enum FileCategory: String {
        case applications = "应用程序"
        case documents = "文档"
        case downloads = "下载"
        case media = "媒体"
        case development = "开发"
        case system = "系统"
        case other = "其他"
    }
    
    // MARK: - 公共方法
    
    /// 将快照数组转换为折线图数据点
    /// - Parameter snapshots: 磁盘快照数组
    /// - Returns: 折线图数据点数组（超过 90 天时进行采样）
    func prepareLineChartData(from snapshots: [DiskSnapshot]) -> [ChartDataPoint] {
        let sortedSnapshots = snapshots.sorted { $0.date < $1.date }
        
        let dataPoints = sortedSnapshots.map { snapshot in
            let usedSpace = snapshot.totalSize - snapshot.availableSize
            return ChartDataPoint(
                date: snapshot.date,
                usedSpace: usedSpace,
                category: nil
            )
        }
        
        // 如果数据点超过 90 个，进行采样以优化性能
        if dataPoints.count > 90 {
            return sampleDataPoints(dataPoints, targetCount: 90)
        }
        
        return dataPoints
    }
    
    /// 对数据点进行采样，减少数据量
    /// - Parameters:
    ///   - dataPoints: 原始数据点数组
    ///   - targetCount: 目标数据点数量
    /// - Returns: 采样后的数据点数组
    private func sampleDataPoints(_ dataPoints: [ChartDataPoint], targetCount: Int) -> [ChartDataPoint] {
        guard dataPoints.count > targetCount else {
            return dataPoints
        }
        
        let interval = Double(dataPoints.count) / Double(targetCount)
        var sampledPoints: [ChartDataPoint] = []
        
        for i in 0..<targetCount {
            let index = Int(Double(i) * interval)
            if index < dataPoints.count {
                sampledPoints.append(dataPoints[index])
            }
        }
        
        // 确保包含最后一个数据点
        if let lastPoint = dataPoints.last, sampledPoints.last?.id != lastPoint.id {
            sampledPoints.append(lastPoint)
        }
        
        return sampledPoints
    }
    
    /// 将快照转换为饼图数据点
    /// - Parameter snapshot: 磁盘快照
    /// - Returns: 饼图数据点数组
    func preparePieChartData(from snapshot: DiskSnapshot) -> [ChartDataPoint] {
        let categoryData = aggregateByCategory(items: snapshot.topItems)
        
        return categoryData.map { category, size in
            ChartDataPoint(
                date: snapshot.date,
                usedSpace: size,
                category: category
            )
        }
        .sorted { $0.usedSpace > $1.usedSpace }
    }
    
    /// 按类别聚合磁盘项
    /// - Parameter items: 磁盘项数组
    /// - Returns: 类别到大小的映射字典
    func aggregateByCategory(items: [DiskItem]) -> [String: Int64] {
        var categoryTotals: [String: Int64] = [:]
        
        for item in items {
            let category = categorizeItem(item)
            categoryTotals[category.rawValue, default: 0] += item.size
        }
        
        return categoryTotals
    }
    
    // MARK: - 私有方法
    
    /// 根据路径和扩展名判断文件类别
    /// - Parameter item: 磁盘项
    /// - Returns: 文件分类
    private func categorizeItem(_ item: DiskItem) -> FileCategory {
        let path = item.path.path
        let pathLower = path.lowercased()
        let pathExtension = item.path.pathExtension.lowercased()
        
        // 应用程序
        if pathLower.contains("/applications/") || pathExtension == "app" {
            return .applications
        }
        
        // 下载
        if pathLower.contains("/downloads/") {
            return .downloads
        }
        
        // 文档
        let documentExtensions = ["pdf", "doc", "docx", "txt", "rtf", "pages", "numbers", "keynote", "xls", "xlsx", "ppt", "pptx"]
        if pathLower.contains("/documents/") || documentExtensions.contains(pathExtension) {
            return .documents
        }
        
        // 媒体文件
        let mediaExtensions = [
            // 图片
            "jpg", "jpeg", "png", "gif", "bmp", "tiff", "svg", "heic", "webp",
            // 视频
            "mp4", "mov", "avi", "mkv", "flv", "wmv", "m4v", "webm",
            // 音频
            "mp3", "wav", "aac", "flac", "m4a", "ogg", "wma"
        ]
        if pathLower.contains("/pictures/") || 
           pathLower.contains("/movies/") || 
           pathLower.contains("/music/") ||
           mediaExtensions.contains(pathExtension) {
            return .media
        }
        
        // 开发相关
        let developmentExtensions = ["swift", "py", "js", "ts", "java", "cpp", "c", "h", "m", "go", "rs", "rb", "php"]
        let developmentPaths = [
            "/developer/", "/xcode/", "/.git/", "/node_modules/", 
            "/build/", "/deriveddata/", "/.gradle/", "/.maven/",
            "/library/caches/", "/library/developer/"
        ]
        if developmentExtensions.contains(pathExtension) || 
           developmentPaths.contains(where: { pathLower.contains($0) }) {
            return .development
        }
        
        // 系统文件
        let systemPaths = ["/system/", "/library/", "/private/", "/usr/", "/bin/", "/sbin/"]
        if systemPaths.contains(where: { pathLower.hasPrefix($0) || pathLower.contains($0) }) {
            return .system
        }
        
        // 其他
        return .other
    }
}
