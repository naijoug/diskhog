//
//  ChartDataPoint.swift
//  DiskHog
//
//  Created on 2025-11-18.
//

import Foundation

/// 表示图表中的一个数据点
struct ChartDataPoint: Identifiable {
    /// 唯一标识符
    let id: UUID
    
    /// 数据点对应的日期
    let date: Date
    
    /// 已使用空间（字节）
    let usedSpace: Int64
    
    /// 分类名称（用于饼图，可选）
    let category: String?
    
    /// 初始化方法
    init(
        id: UUID = UUID(),
        date: Date,
        usedSpace: Int64,
        category: String? = nil
    ) {
        self.id = id
        self.date = date
        self.usedSpace = usedSpace
        self.category = category
    }
}
