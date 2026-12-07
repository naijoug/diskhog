//
//  DiskSnapshot.swift
//  DiskHog
//
//  Created on 2025-11-18.
//

import Foundation

/// 表示某个时间点的磁盘占用快照
struct DiskSnapshot: Identifiable, Codable {
    /// 唯一标识符
    let id: UUID
    
    /// 快照创建日期
    let date: Date
    
    /// 磁盘总大小（字节）
    let totalSize: Int64
    
    /// 可用空间大小（字节）
    let availableSize: Int64
    
    /// 占用空间最大的前 20 个项目摘要；新快照不保留浏览用的子目录树。
    let topItems: [DiskItem]
    
    enum Source: String, Codable { case automatic, manual }
    var source: Source?
    var analysis: UsageAnalysis?
    /// System estimate including space macOS can reclaim; optional for legacy JSON.
    var availableForImportantUsage: Int64?

    /// 初始化方法
    init(
        id: UUID = UUID(),
        date: Date,
        totalSize: Int64,
        availableSize: Int64,
        topItems: [DiskItem],
        source: Source? = nil,
        analysis: UsageAnalysis? = nil,
        availableForImportantUsage: Int64? = nil
    ) {
        self.source = source
        self.analysis = analysis
        self.availableForImportantUsage = availableForImportantUsage
        self.id = id
        self.date = date
        self.totalSize = totalSize
        self.availableSize = availableSize
        self.topItems = topItems.map { item in
            var summary = item
            summary.children = nil
            return summary
        }
    }

    var isSummaryOnly: Bool {
        analysis?.isSummaryOnly == true
    }

    func summarized() -> DiskSnapshot {
        var copy = self
        copy.analysis = analysis?.summarized()
        return copy
    }
}
