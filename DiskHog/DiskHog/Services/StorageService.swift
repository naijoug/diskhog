//
//  StorageService.swift
//  DiskHog
//
//  Created on 2025-11-18.
//

import Foundation

protocol SnapshotStoring: AnyObject {
    func saveSnapshot(_ snapshot: DiskSnapshot) throws
    func loadSnapshots() throws -> [DiskSnapshot]
    func deleteOldSnapshots(olderThan days: Int) throws
    func getLatestSnapshot() -> DiskSnapshot?
}

/// 管理磁盘快照的持久化存储服务
class StorageService: SnapshotStoring {
    
    // MARK: - Properties
    
    /// 应用支持目录路径
    private let appSupportDirectory: URL
    
    /// JSON 编码器
    private let encoder: JSONEncoder
    
    /// JSON 解码器
    private let decoder: JSONDecoder
    
    /// 文件管理器
    private let fileManager: FileManager
    
    // MARK: - Initialization
    
    /// 初始化存储服务
    /// - Parameters:
    ///   - appSupportDirectory: 可选的存储目录，测试可传入临时目录以避免污染真实数据
    ///   - fileManager: 文件管理器实例
    /// - Throws: 如果无法创建应用支持目录则抛出错误
    init(appSupportDirectory: URL? = nil, fileManager: FileManager = .default) throws {
        self.fileManager = fileManager
        
        if let appSupportDirectory {
            self.appSupportDirectory = appSupportDirectory
        } else {
            // 获取应用支持目录
            guard let appSupport = fileManager.urls(
                for: .applicationSupportDirectory,
                in: .userDomainMask
            ).first else {
                Logger.shared.error("无法找到应用支持目录")
                throw DiskHogError.storageError(reason: "无法找到应用支持目录")
            }
            
            // 创建 DiskHog 子目录
            self.appSupportDirectory = appSupport.appendingPathComponent("DiskHog", isDirectory: true)
        }
        
        // 配置 JSON 编码器和解码器
        self.encoder = JSONEncoder()
        self.encoder.dateEncodingStrategy = .iso8601
        self.encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        
        self.decoder = JSONDecoder()
        self.decoder.dateDecodingStrategy = .iso8601
        
        // 创建目录（如果不存在）
        try createDirectoryIfNeeded()
        
        Logger.shared.info("StorageService 初始化成功: \(self.appSupportDirectory.path)")
    }
    
    // MARK: - Public Methods
    
    /// 保存快照到文件系统
    /// - Parameter snapshot: 要保存的磁盘快照
    /// - Throws: 如果保存失败则抛出错误
    func saveSnapshot(_ snapshot: DiskSnapshot) throws {
        let fileName = generateFileName(for: snapshot.date)
        let fileURL = appSupportDirectory.appendingPathComponent(fileName)
        
        Logger.shared.info("保存快照: \(fileName)")
        
        do {
            let data = try encoder.encode(snapshot)
            try data.write(to: fileURL, options: .atomic)
            Logger.shared.info("快照保存成功: \(fileName), 大小: \(data.count) 字节")
        } catch let error as EncodingError {
            Logger.shared.error("快照序列化失败: \(error.localizedDescription)")
            throw DiskHogError.serializationError(underlying: error)
        } catch {
            Logger.shared.error("快照保存失败: \(error.localizedDescription)")
            throw DiskHogError.storageError(reason: error.localizedDescription)
        }
    }
    
    /// 从文件系统加载所有快照
    /// - Returns: 快照数组，按日期降序排列
    /// - Throws: 如果加载失败则抛出错误
    func loadSnapshots() throws -> [DiskSnapshot] {
        try loadSnapshotFiles().map(\.snapshot)
    }

    private func loadSnapshotFiles() throws -> [(url: URL, snapshot: DiskSnapshot)] {
        Logger.shared.info("加载快照")
        var snapshots: [(url: URL, snapshot: DiskSnapshot)] = []
        
        do {
            let fileURLs = try fileManager.contentsOfDirectory(
                at: appSupportDirectory,
                includingPropertiesForKeys: nil,
                options: .skipsHiddenFiles
            )
            
            // 只处理 JSON 文件
            let jsonFiles = fileURLs.filter { $0.pathExtension == "json" }
            Logger.shared.info("找到 \(jsonFiles.count) 个快照文件")
            
            for fileURL in jsonFiles {
                do {
                    let data = try Data(contentsOf: fileURL)
                    let snapshot = try decoder.decode(DiskSnapshot.self, from: data)
                    snapshots.append((fileURL, snapshot))
                } catch let error as DecodingError {
                    Logger.shared.warning("无法解析快照文件 \(fileURL.lastPathComponent): \(error.localizedDescription)")
                } catch {
                    Logger.shared.warning("无法加载快照文件 \(fileURL.lastPathComponent): \(error.localizedDescription)")
                }
            }

            guard jsonFiles.isEmpty || !snapshots.isEmpty else {
                throw DiskHogError.storageError(reason: "无法读取已有历史快照，请检查快照文件及目录权限。")
            }
            
            // 按日期降序排列
            snapshots.sort { $0.snapshot.date > $1.snapshot.date }
            Logger.shared.info("成功加载 \(snapshots.count) 个快照")
            
        } catch let error as DiskHogError {
            Logger.shared.error("加载快照失败: \(error.localizedDescription)")
            throw error
        } catch {
            Logger.shared.error("加载快照失败: \(error.localizedDescription)")
            throw DiskHogError.storageError(reason: error.localizedDescription)
        }
        
        return snapshots
    }
    
    /// 删除超过指定天数的旧快照
    /// - Parameter days: 保留天数
    /// - Throws: 如果删除失败则抛出错误
    func deleteOldSnapshots(olderThan days: Int) throws {
        guard days > 0 else { return }
        
        let cutoffDate = Calendar.current.date(
            byAdding: .day,
            value: -days,
            to: Date()
        ) ?? Date()
        
        Logger.shared.info("删除 \(days) 天前的旧快照")
        
        do {
            let snapshots = try loadSnapshotFiles()
            var deletedCount = 0
            
            for record in snapshots {
                if record.snapshot.date < cutoffDate {
                    let fileURL = record.url
                    let fileName = fileURL.lastPathComponent
                    
                    do {
                        try fileManager.removeItem(at: fileURL)
                        deletedCount += 1
                        Logger.shared.debug("删除旧快照: \(fileName)")
                    } catch {
                        Logger.shared.warning("无法删除快照文件 \(fileName): \(error.localizedDescription)")
                        throw error
                    }
                }
            }
            
            Logger.shared.info("删除了 \(deletedCount) 个旧快照")
        } catch let error as DiskHogError {
            Logger.shared.error("删除旧快照失败: \(error.localizedDescription)")
            throw error
        } catch {
            Logger.shared.error("删除旧快照失败: \(error.localizedDescription)")
            throw DiskHogError.storageError(reason: error.localizedDescription)
        }
    }
    
    /// 获取最新的快照
    /// - Returns: 最新的快照，如果没有快照则返回 nil
    func getLatestSnapshot() -> DiskSnapshot? {
        do {
            let snapshots = try loadSnapshots()
            if let latest = snapshots.first {
                Logger.shared.info("获取最新快照: \(generateFileName(for: latest.date))")
            } else {
                Logger.shared.info("没有找到快照")
            }
            return snapshots.first // 已按日期降序排列
        } catch {
            Logger.shared.error("无法加载快照: \(error.localizedDescription)")
            return nil
        }
    }
    
    // MARK: - Private Methods
    
    /// 创建应用支持目录（如果不存在）
    private func createDirectoryIfNeeded() throws {
        var isDirectory: ObjCBool = false
        if fileManager.fileExists(atPath: appSupportDirectory.path, isDirectory: &isDirectory) {
            guard isDirectory.boolValue else {
                throw DiskHogError.storageError(reason: "应用支持路径不是目录：\(appSupportDirectory.path)")
            }
        } else {
            do {
                try fileManager.createDirectory(
                    at: appSupportDirectory,
                    withIntermediateDirectories: true,
                    attributes: nil
                )
                Logger.shared.info("创建应用支持目录: \(appSupportDirectory.path)")
            } catch {
                Logger.shared.error("创建目录失败: \(error.localizedDescription)")
                throw DiskHogError.storageError(reason: error.localizedDescription)
            }
        }
    }
    
    /// 为指定日期生成文件名
    /// - Parameter date: 快照日期
    /// - Returns: 格式化的文件名（例如：snapshot_2025-11-18.json）
    private func generateFileName(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let dateString = formatter.string(from: date)
        return "snapshot_\(dateString).json"
    }
}

final class InMemoryStorageService: SnapshotStoring {
    private var snapshots: [DiskSnapshot] = []

    func saveSnapshot(_ snapshot: DiskSnapshot) throws {
        snapshots.removeAll {
            Calendar.current.isDate($0.date, inSameDayAs: snapshot.date)
        }
        snapshots.append(snapshot)
        snapshots.sort { $0.date > $1.date }
    }

    func loadSnapshots() throws -> [DiskSnapshot] {
        snapshots
    }

    func deleteOldSnapshots(olderThan days: Int) throws {
        guard days > 0 else { return }

        let cutoffDate = Calendar.current.date(
            byAdding: .day,
            value: -days,
            to: Date()
        ) ?? Date()

        snapshots.removeAll { $0.date < cutoffDate }
    }

    func getLatestSnapshot() -> DiskSnapshot? {
        snapshots.first
    }
}
