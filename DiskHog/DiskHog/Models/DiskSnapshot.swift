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
    
    /// 初始化方法
    init(
        id: UUID = UUID(),
        date: Date,
        totalSize: Int64,
        availableSize: Int64,
        topItems: [DiskItem]
    ) {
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
}
