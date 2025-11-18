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

/// 日志记录器
class Logger {
    /// 单例实例
    static let shared = Logger()
    
    /// 日志文件 URL
    private let logFileURL: URL
    
    /// 日志级别
    enum Level: String {
        case debug = "DEBUG"
        case info = "INFO"
        case warning = "WARNING"
        case error = "ERROR"
    }
    
    private init() {
        // 创建日志文件路径
        let appSupportURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let logDirectory = appSupportURL.appendingPathComponent("DiskHog/Logs", isDirectory: true)
        
        // 确保日志目录存在
        try? FileManager.default.createDirectory(at: logDirectory, withIntermediateDirectories: true)
        
        // 使用日期作为日志文件名
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd"
        let dateString = dateFormatter.string(from: Date())
        
        logFileURL = logDirectory.appendingPathComponent("diskhog-\(dateString).log")
    }
    
    /// 记录日志
    /// - Parameters:
    ///   - message: 日志消息
    ///   - level: 日志级别
    ///   - file: 文件名
    ///   - function: 函数名
    ///   - line: 行号
    func log(_ message: String, level: Level = .info, file: String = #file, function: String = #function, line: Int = #line) {
        let timestamp = ISO8601DateFormatter().string(from: Date())
        let fileName = (file as NSString).lastPathComponent
        let logMessage = "[\(timestamp)] [\(level.rawValue)] [\(fileName):\(line)] \(function) - \(message)\n"
        
        // 打印到控制台
        print(logMessage, terminator: "")
        
        // 写入文件
        if let data = logMessage.data(using: .utf8) {
            if FileManager.default.fileExists(atPath: logFileURL.path) {
                // 追加到现有文件
                if let fileHandle = try? FileHandle(forWritingTo: logFileURL) {
                    fileHandle.seekToEndOfFile()
                    fileHandle.write(data)
                    try? fileHandle.close()
                }
            } else {
                // 创建新文件
                try? data.write(to: logFileURL)
            }
        }
    }
    
    /// 记录调试信息
    func debug(_ message: String, file: String = #file, function: String = #function, line: Int = #line) {
        log(message, level: .debug, file: file, function: function, line: line)
    }
    
    /// 记录信息
    func info(_ message: String, file: String = #file, function: String = #function, line: Int = #line) {
        log(message, level: .info, file: file, function: function, line: line)
    }
    
    /// 记录警告
    func warning(_ message: String, file: String = #file, function: String = #function, line: Int = #line) {
        log(message, level: .warning, file: file, function: function, line: line)
    }
    
    /// 记录错误
    func error(_ message: String, file: String = #file, function: String = #function, line: Int = #line) {
        log(message, level: .error, file: file, function: function, line: line)
    }
    
    /// 清理旧日志文件（保留最近 7 天）
    func cleanOldLogs() {
        let appSupportURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let logDirectory = appSupportURL.appendingPathComponent("DiskHog/Logs", isDirectory: true)
        
        guard let logFiles = try? FileManager.default.contentsOfDirectory(at: logDirectory, includingPropertiesForKeys: [.creationDateKey]) else {
            return
        }
        
        let sevenDaysAgo = Calendar.current.date(byAdding: .day, value: -7, to: Date())!
        
        for logFile in logFiles {
            if let creationDate = try? logFile.resourceValues(forKeys: [.creationDateKey]).creationDate,
               creationDate < sevenDaysAgo {
                try? FileManager.default.removeItem(at: logFile)
            }
        }
    }
}
