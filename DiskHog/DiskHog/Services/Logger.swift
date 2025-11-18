//
//  Logger.swift
//  DiskHog
//
//  Created on 2025-11-18.
//

import Foundation

/// 简单的日志记录器
class Logger {
    static let shared = Logger()
    
    private init() {}
    
    /// 记录信息级别日志
    func info(_ message: String) {
        log(level: "INFO", message: message)
    }
    
    /// 记录警告级别日志
    func warning(_ message: String) {
        log(level: "WARNING", message: message)
    }
    
    /// 记录错误级别日志
    func error(_ message: String) {
        log(level: "ERROR", message: message)
    }
    
    /// 记录调试级别日志
    func debug(_ message: String) {
        #if DEBUG
        log(level: "DEBUG", message: message)
        #endif
    }
    
    /// 内部日志记录方法
    private func log(level: String, message: String) {
        let timestamp = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
        print("[\(timestamp)] [\(level)] \(message)")
    }
    
    /// 清理旧日志文件（保留最近 7 天）
    func cleanOldLogs() {
        // 简化实现：仅记录日志，不实际清理文件
        debug("清理旧日志文件")
    }
}
