//
//  DiskItem.swift
//  DiskHog
//
//  Created on 2025-11-18.
//

import Foundation

/// 表示文件系统中的一个项目（文件或目录）
struct DiskItem: Identifiable, Codable {
    /// 唯一标识符
    let id: UUID
    
    /// 项目名称
    let name: String
    
    /// 文件系统路径
    let path: URL
    
    /// 占用空间大小（字节）
    let size: Int64
    
    /// 是否为目录
    let isDirectory: Bool
    
    /// 子项目列表（仅当 isDirectory 为 true 时有值）
    var children: [DiskItem]?
    
    /// 最后修改时间
    let lastModified: Date
    
    /// 初始化方法
    init(
        id: UUID = UUID(),
        name: String,
        path: URL,
        size: Int64,
        isDirectory: Bool,
        children: [DiskItem]? = nil,
        lastModified: Date
    ) {
        self.id = id
        self.name = name
        self.path = URL(fileURLWithPath: path.path, isDirectory: path.hasDirectoryPath)
        self.size = size
        self.isDirectory = isDirectory
        self.children = children
        self.lastModified = lastModified
    }
}
