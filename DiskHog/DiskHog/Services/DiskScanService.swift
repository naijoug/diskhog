//
//  DiskScanService.swift
//  DiskHog
//
//  Created on 2025-11-18.
//

import Foundation
import Combine

/// 磁盘扫描服务，负责扫描文件系统并计算磁盘占用
@MainActor
class DiskScanService: ObservableObject {
    /// 扫描进度（0.0 到 1.0）
    @Published var scanProgress: Double = 0.0
    
    /// 是否正在扫描
    @Published var isScanning: Bool = false
    
    private let fileManager = FileManager.default
    private var scannedItemCount = 0
    private var totalItemCount = 0
    
    /// 扫描指定目录
    /// - Parameters:
    ///   - url: 要扫描的目录 URL
    ///   - maxDepth: 最大扫描深度
    /// - Returns: 包含目录结构和大小信息的 DiskItem
    func scanDirectory(at url: URL, maxDepth: Int = 5) async throws -> DiskItem {
        Logger.shared.info("开始扫描目录: \(url.path)")
        
        isScanning = true
        scanProgress = 0.0
        scannedItemCount = 0
        
        defer {
            isScanning = false
            scanProgress = 1.0
        }
        
        // 验证路径是否存在
        guard fileManager.fileExists(atPath: url.path) else {
            Logger.shared.error("路径不存在: \(url.path)")
            throw DiskHogError.invalidPath
        }
        
        do {
            let result = try await scanDirectoryRecursive(at: url, currentDepth: 0, maxDepth: maxDepth)
            Logger.shared.info("扫描完成: \(url.path), 大小: \(result.size) 字节")
            return result
        } catch let error as DiskHogError {
            Logger.shared.error("扫描失败: \(error.localizedDescription)")
            throw error
        } catch {
            Logger.shared.error("扫描失败: \(error.localizedDescription)")
            throw DiskHogError.scanFailed(reason: error.localizedDescription)
        }
    }
    
    /// 递归扫描目录的内部实现
    private func scanDirectoryRecursive(at url: URL, currentDepth: Int, maxDepth: Int) async throws -> DiskItem {
        // 获取文件属性
        let attributes: [FileAttributeKey: Any]
        do {
            attributes = try fileManager.attributesOfItem(atPath: url.path)
        } catch {
            Logger.shared.warning("无法获取文件属性: \(url.path) - \(error.localizedDescription)")
            throw DiskHogError.permissionDenied(path: url.path)
        }
        
        let modificationDate = attributes[.modificationDate] as? Date ?? Date()
        let isDirectory = (attributes[.type] as? FileAttributeType) == .typeDirectory
        
        var children: [DiskItem]? = nil
        var totalSize: Int64 = 0
        
        if isDirectory && currentDepth < maxDepth {
            // 扫描子目录
            do {
                let contents = try fileManager.contentsOfDirectory(
                    at: url,
                    includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey],
                    options: [.skipsHiddenFiles]
                )
                
                var childItems: [DiskItem] = []
                
                for itemURL in contents {
                    do {
                        let childItem = try await scanDirectoryRecursive(
                            at: itemURL,
                            currentDepth: currentDepth + 1,
                            maxDepth: maxDepth
                        )
                        childItems.append(childItem)
                        totalSize += childItem.size
                        
                        // 更新进度（每扫描 100 个项目更新一次）
                        scannedItemCount += 1
                        if scannedItemCount % 100 == 0 {
                            scanProgress = min(0.95, Double(scannedItemCount) / Double(max(totalItemCount, 1000)))
                        }
                    } catch let error as DiskHogError {
                        // 跳过权限被拒绝的文件/目录
                        if case .permissionDenied = error {
                            Logger.shared.debug("跳过无权限访问的项目: \(itemURL.path)")
                            continue
                        }
                        throw error
                    } catch {
                        Logger.shared.warning("跳过无法访问的项目: \(itemURL.path) - \(error.localizedDescription)")
                        continue
                    }
                }
                
                children = childItems.sorted { $0.size > $1.size }
            } catch {
                // 处理权限错误，记录但不中断扫描
                Logger.shared.warning("无法访问目录: \(url.path) - \(error.localizedDescription)")
                throw DiskHogError.permissionDenied(path: url.path)
            }
        } else if !isDirectory {
            // 文件大小
            totalSize = attributes[.size] as? Int64 ?? 0
        } else {
            // 达到最大深度，计算目录总大小
            do {
                totalSize = try calculateDirectorySize(at: url)
            } catch {
                Logger.shared.warning("无法计算目录大小: \(url.path)")
                totalSize = 0
            }
        }
        
        return DiskItem(
            name: url.lastPathComponent,
            path: url,
            size: totalSize,
            isDirectory: isDirectory,
            children: children,
            lastModified: modificationDate
        )
    }
    
    /// 计算目录的总大小
    /// - Parameter url: 目录 URL
    /// - Returns: 目录总大小（字节）
    func calculateDirectorySize(at url: URL) throws -> Int64 {
        var totalSize: Int64 = 0
        
        guard let enumerator = fileManager.enumerator(
            at: url,
            includingPropertiesForKeys: [.fileSizeKey, .isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            Logger.shared.warning("无法创建目录枚举器: \(url.path)")
            throw DiskHogError.permissionDenied(path: url.path)
        }
        
        for case let fileURL as URL in enumerator {
            do {
                let resourceValues = try fileURL.resourceValues(forKeys: [.fileSizeKey, .isDirectoryKey])
                
                // 只计算文件大小，不计算目录本身
                if let isDirectory = resourceValues.isDirectory, !isDirectory {
                    totalSize += Int64(resourceValues.fileSize ?? 0)
                }
            } catch {
                // 跳过无法访问的文件
                Logger.shared.debug("跳过文件: \(fileURL.path) - \(error.localizedDescription)")
                continue
            }
        }
        
        return totalSize
    }
    
    /// 获取用户主目录的顶级目录列表
    /// - Returns: 顶级目录 URL 数组
    func getTopLevelDirectories() -> [URL] {
        let homeDirectory = fileManager.homeDirectoryForCurrentUser
        
        do {
            let contents = try fileManager.contentsOfDirectory(
                at: homeDirectory,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            )
            
            // 过滤出目录
            let directories = contents.filter { url in
                guard let resourceValues = try? url.resourceValues(forKeys: [.isDirectoryKey]),
                      let isDirectory = resourceValues.isDirectory else {
                    return false
                }
                return isDirectory
            }
            
            Logger.shared.info("找到 \(directories.count) 个顶级目录")
            return directories.sorted { $0.lastPathComponent < $1.lastPathComponent }
        } catch {
            Logger.shared.error("无法读取主目录: \(error.localizedDescription)")
            return []
        }
    }
}
