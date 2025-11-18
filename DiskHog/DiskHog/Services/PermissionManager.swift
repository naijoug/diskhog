//
//  PermissionManager.swift
//  DiskHog
//
//  Created on 2025-11-18.
//

import Foundation

/// 权限管理器，负责检测和管理应用权限
class PermissionManager {
    static let shared = PermissionManager()
    
    private init() {}
    
    /// 检查是否有完全磁盘访问权限
    /// - Returns: 如果有权限返回 true，否则返回 false
    func hasFullDiskAccess() -> Bool {
        // 尝试访问一个通常需要完全磁盘访问权限的路径
        // 例如：~/Library/Safari 或其他受保护的目录
        let testPaths = [
            FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library")
                .appendingPathComponent("Safari"),
            FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library")
                .appendingPathComponent("Mail")
        ]
        
        for testPath in testPaths {
            // 尝试读取目录内容
            do {
                _ = try FileManager.default.contentsOfDirectory(
                    at: testPath,
                    includingPropertiesForKeys: nil,
                    options: []
                )
                // 如果能成功读取，说明有权限
                Logger.shared.info("检测到完全磁盘访问权限")
                return true
            } catch {
                // 继续尝试下一个路径
                continue
            }
        }
        
        // 所有测试路径都无法访问，可能没有权限
        Logger.shared.warning("未检测到完全磁盘访问权限")
        return false
    }
    
    /// 检查是否是首次启动
    /// - Returns: 如果是首次启动返回 true，否则返回 false
    func isFirstLaunch() -> Bool {
        let hasCompletedFirstLaunch = UserDefaults.standard.bool(forKey: "hasCompletedFirstLaunch")
        return !hasCompletedFirstLaunch
    }
    
    /// 标记首次启动已完成
    func markFirstLaunchCompleted() {
        UserDefaults.standard.set(true, forKey: "hasCompletedFirstLaunch")
        Logger.shared.info("首次启动已完成")
    }
}
