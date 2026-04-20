//
//  PermissionManager.swift
//  DiskHog
//
//  Created on 2025-11-18.
//

import Foundation

protocol PermissionManaging: AnyObject {
    func hasFullDiskAccess() -> Bool
    func isFirstLaunch() -> Bool
    func markFirstLaunchCompleted()
}

/// 权限管理器，负责检测和管理应用权限
class PermissionManager: PermissionManaging {
    static let shared = PermissionManager()
    
    private let fileManager: FileManager
    private let userDefaults: UserDefaults
    private let homeDirectoryProvider: () -> URL
    
    private convenience init() {
        self.init(
            fileManager: .default,
            userDefaults: .standard,
            homeDirectoryProvider: { FileManager.default.homeDirectoryForCurrentUser }
        )
    }
    
    init(
        fileManager: FileManager = .default,
        userDefaults: UserDefaults = .standard,
        homeDirectoryProvider: @escaping () -> URL = { FileManager.default.homeDirectoryForCurrentUser }
    ) {
        self.fileManager = fileManager
        self.userDefaults = userDefaults
        self.homeDirectoryProvider = homeDirectoryProvider
    }
    
    /// 获取当前用户主目录。
    /// 该应用现在按直接发行工具运行，不再依赖沙盒路径修正。
    private func homeDirectory() -> URL {
        homeDirectoryProvider()
    }
    
    /// 检查是否有完全磁盘访问权限
    /// - Returns: 如果有权限返回 true，否则返回 false
    func hasFullDiskAccess() -> Bool {
        Logger.shared.debug("开始检测完全磁盘访问权限...")
        
        let homeDirectory = homeDirectory()
        Logger.shared.debug("用户主目录: \(homeDirectory.path)")
        
        // 使用多种方法检测完全磁盘访问权限
        
        // 方法1: 尝试访问 TCC 数据库（最可靠的方法）
        let tccPath = homeDirectory
            .appendingPathComponent("Library")
            .appendingPathComponent("Application Support")
            .appendingPathComponent("com.apple.TCC")
            .appendingPathComponent("TCC.db")
        
        Logger.shared.debug("检查 TCC.db: \(tccPath.path)")
        if fileManager.isReadableFile(atPath: tccPath.path) {
            Logger.shared.info("✅ 检测到完全磁盘访问权限 (TCC.db 可读)")
            return true
        } else {
            Logger.shared.debug("❌ TCC.db 不可读")
        }
        
        // 方法2: 尝试访问受保护的系统目录
        let protectedPaths = [
            // Safari 数据
            ("Safari", homeDirectory
                .appendingPathComponent("Library")
                .appendingPathComponent("Safari")),
            // Mail 数据
            ("Mail", homeDirectory
                .appendingPathComponent("Library")
                .appendingPathComponent("Mail")),
            // Messages 数据
            ("Messages", homeDirectory
                .appendingPathComponent("Library")
                .appendingPathComponent("Messages"))
        ]
        
        for (name, testPath) in protectedPaths {
            Logger.shared.debug("检查 \(name): \(testPath.path)")
            
            // 检查目录是否存在
            var isDirectory: ObjCBool = false
            guard fileManager.fileExists(atPath: testPath.path, isDirectory: &isDirectory),
                  isDirectory.boolValue else {
                Logger.shared.debug("⚠️  \(name) 目录不存在")
                continue
            }
            
            // 尝试读取目录内容
            do {
                let contents = try fileManager.contentsOfDirectory(
                    at: testPath,
                    includingPropertiesForKeys: [.isReadableKey],
                    options: [.skipsHiddenFiles]
                )
                
                Logger.shared.debug("✅ \(name) 可访问，包含 \(contents.count) 个项目")
                
                // 如果能成功读取内容，说明有权限
                if !contents.isEmpty {
                    Logger.shared.info("✅ 检测到完全磁盘访问权限 (可访问 \(name))")
                    return true
                }
            } catch let error as NSError {
                // 检查错误类型
                Logger.shared.debug("❌ 无法访问 \(name): \(error.localizedDescription) (code: \(error.code))")
                
                // 如果是权限错误（NSFileReadNoPermissionError），继续尝试其他路径
                if error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoPermissionError {
                    Logger.shared.debug("   原因: 权限不足")
                    continue
                }
                // 其他错误也继续尝试
                continue
            }
        }
        
        // 所有测试都失败，可能没有权限
        Logger.shared.warning("❌ 未检测到完全磁盘访问权限 - 所有检测方法都失败")
        return false
    }
    
    /// 检查是否是首次启动
    /// - Returns: 如果是首次启动返回 true，否则返回 false
    func isFirstLaunch() -> Bool {
        let hasCompletedFirstLaunch = userDefaults.bool(forKey: "hasCompletedFirstLaunch")
        return !hasCompletedFirstLaunch
    }
    
    /// 标记首次启动已完成
    func markFirstLaunchCompleted() {
        userDefaults.set(true, forKey: "hasCompletedFirstLaunch")
        Logger.shared.info("首次启动已完成")
    }
}
