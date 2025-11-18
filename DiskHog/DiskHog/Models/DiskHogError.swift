//
//  DiskHogError.swift
//  DiskHog
//
//  Created on 2025-11-18.
//

import Foundation

/// DiskHog 应用程序的错误类型
enum DiskHogError: LocalizedError {
    /// 权限被拒绝
    case permissionDenied(path: String)
    
    /// 扫描失败
    case scanFailed(reason: String)
    
    /// 存储错误
    case storageError(reason: String)
    
    /// 无效的路径
    case invalidPath
    
    /// 文件系统错误
    case fileSystemError(underlying: Error)
    
    /// 数据序列化错误
    case serializationError(underlying: Error)
    
    // MARK: - LocalizedError
    
    var errorDescription: String? {
        switch self {
        case .permissionDenied(let path):
            return "无法访问: \(path)"
        case .scanFailed(let reason):
            return "扫描失败: \(reason)"
        case .storageError(let reason):
            return "存储错误: \(reason)"
        case .invalidPath:
            return "无效的路径"
        case .fileSystemError(let error):
            return "文件系统错误: \(error.localizedDescription)"
        case .serializationError(let error):
            return "数据序列化错误: \(error.localizedDescription)"
        }
    }
    
    var failureReason: String? {
        switch self {
        case .permissionDenied:
            return "应用程序没有访问该路径的权限"
        case .scanFailed:
            return "磁盘扫描过程中发生错误"
        case .storageError:
            return "保存或加载数据时发生错误"
        case .invalidPath:
            return "提供的路径不存在或无效"
        case .fileSystemError:
            return "访问文件系统时发生错误"
        case .serializationError:
            return "转换数据格式时发生错误"
        }
    }
    
    var recoverySuggestion: String? {
        switch self {
        case .permissionDenied:
            return "请在系统偏好设置 > 安全性与隐私 > 完全磁盘访问权限中授予 DiskHog 访问权限"
        case .scanFailed:
            return "请检查磁盘状态并重试"
        case .storageError:
            return "请确保有足够的磁盘空间并重试"
        case .invalidPath:
            return "请选择一个有效的路径"
        case .fileSystemError:
            return "请检查文件系统状态并重试"
        case .serializationError:
            return "请尝试重新扫描或清除应用数据"
        }
    }
}
