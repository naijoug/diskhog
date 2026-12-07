//
//  StorageService.swift
//  DiskHog
//
//  Created on 2025-11-18.
//

import Foundation
import Darwin

protocol SnapshotStoring: AnyObject {
    func saveSnapshot(_ snapshot: DiskSnapshot) throws
    func loadSnapshots() throws -> [DiskSnapshot]
    func deleteOldSnapshots(olderThan days: Int) throws
    func getLatestSnapshot() -> DiskSnapshot?
    func loadHistory() async throws -> [DiskSnapshot]
    func saveAndPrune(_ snapshot: DiskSnapshot, olderThan days: Int) async throws -> SnapshotSaveResult
    func loadSnapshot(id: UUID) async throws -> DiskSnapshot?
    func loadShallowEntrySizes(snapshotIDs: Set<UUID>) async throws -> [UUID: [String: Int64]]
}

struct SnapshotSaveResult {
    let history: [DiskSnapshot]
    let cleanupWarning: String?
}

extension SnapshotStoring {
    func loadHistory() async throws -> [DiskSnapshot] { try loadSnapshots() }

    func saveAndPrune(_ snapshot: DiskSnapshot, olderThan days: Int) async throws -> SnapshotSaveResult {
        try Task.checkCancellation()
        try saveSnapshot(snapshot)
        var warning: String?
        do { try deleteOldSnapshots(olderThan: days) }
        catch { warning = error.localizedDescription }
        return SnapshotSaveResult(history: try loadSnapshots(), cleanupWarning: warning)
    }

    func loadSnapshot(id: UUID) async throws -> DiskSnapshot? {
        try loadSnapshots().first { $0.id == id }
    }

    func loadShallowEntrySizes(snapshotIDs: Set<UUID>) async throws -> [UUID: [String: Int64]] {
        guard !snapshotIDs.isEmpty else { return [:] }
        var result: [UUID: [String: Int64]] = [:]
        for snapshot in try loadSnapshots() where snapshotIDs.contains(snapshot.id) {
            result[snapshot.id] = StorageService.extractShallowEntrySizes(from: snapshot)
        }
        return result
    }
}

/// 管理磁盘快照的持久化存储服务
class StorageService: SnapshotStoring {
    private struct UsageAnalysisSummaryPayload: Decodable {
        let version: Int
        let volumeID: String
        let scope: [String]
        let metric: String
        let startedAt: Date

        func toSummaryAnalysis() -> UsageAnalysis {
            UsageAnalysis(
                version: version,
                volumeID: volumeID,
                scope: scope,
                metric: metric,
                startedAt: startedAt,
                entries: [],
                isSummaryOnly: true
            )
        }
    }

    private struct DiskSnapshotSummaryPayload: Decodable {
        let id: UUID
        let date: Date
        let totalSize: Int64
        let availableSize: Int64
        let topItems: [DiskItem]
        let source: DiskSnapshot.Source?
        let analysis: UsageAnalysisSummaryPayload?
        let availableForImportantUsage: Int64?

        func toSummarySnapshot() -> DiskSnapshot {
            DiskSnapshot(
                id: id,
                date: date,
                totalSize: totalSize,
                availableSize: availableSize,
                topItems: topItems,
                source: source,
                analysis: analysis?.toSummaryAnalysis(),
                availableForImportantUsage: availableForImportantUsage
            )
        }
    }

    private struct CachedSnapshotHeaderEntry: Codable {
        let fileName: String
        let fileSize: Int64
        let modifiedAt: TimeInterval
        let summary: DiskSnapshot

        func matches(fileSize: Int64, modifiedAt: TimeInterval) -> Bool {
            self.fileSize == fileSize && abs(self.modifiedAt - modifiedAt) < 0.001
        }

        func normalizedSummary() -> DiskSnapshot {
            summary.summarized()
        }
    }

    private struct CachedSnapshotShallowEntry: Codable {
        let snapshotID: UUID
        let fileSize: Int64
        let modifiedAt: TimeInterval
        let entrySizes: [String: Int64]

        func matches(snapshotID: UUID, fileSize: Int64, modifiedAt: TimeInterval) -> Bool {
            self.snapshotID == snapshotID &&
                self.fileSize == fileSize &&
                abs(self.modifiedAt - modifiedAt) < 0.001
        }
    }
    
    // MARK: - Properties
    
    /// 应用支持目录路径
    private let appSupportDirectory: URL
    private let indexCacheURL: URL?
    private var shallowCacheURL: URL? {
        indexCacheURL?.deletingLastPathComponent().appendingPathComponent("snapshot-shallow-v1.json")
    }
    
    /// JSON 编码器
    private let encoder: JSONEncoder
    
    /// JSON 解码器
    private let decoder: JSONDecoder
    
    /// 文件管理器
    private let fileManager: FileManager
    // Synchronous legacy callers and background production operations share one lock.
    private let lock = NSRecursiveLock()
    private var snapshotURLsByID: [UUID: URL] = [:]
    private var inMemoryIndex: [String: CachedSnapshotHeaderEntry] = [:]

    func loadHistory() async throws -> [DiskSnapshot] {
        let task = Task.detached(priority: .utility) {
            let summaries = try self.lock.withLock {
                try self.loadSnapshotSummaryFilesLocked().map(\.snapshot)
            }
            Darwin.malloc_zone_pressure_relief(nil, 0)
            return summaries
        }
        return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
    }

    func loadSnapshot(id: UUID) async throws -> DiskSnapshot? {
        try Task.checkCancellation()
        let task = Task.detached(priority: .userInitiated) {
            try self.lock.withLock {
                try Task.checkCancellation()
                return try self.loadFullSnapshotLocked(id: id)
            }
        }
        return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
    }

    func loadShallowEntrySizes(snapshotIDs: Set<UUID>) async throws -> [UUID: [String: Int64]] {
        guard !snapshotIDs.isEmpty else { return [:] }
        try Task.checkCancellation()
        let task = Task.detached(priority: .userInitiated) {
            let sizes = try self.lock.withLock {
                try Task.checkCancellation()
                return try self.loadShallowEntrySizesLocked(snapshotIDs: snapshotIDs)
            }
            Darwin.malloc_zone_pressure_relief(nil, 0)
            return sizes
        }
        return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
    }

    func saveAndPrune(_ snapshot: DiskSnapshot, olderThan days: Int) async throws -> SnapshotSaveResult {
        try Task.checkCancellation()
        let task = Task.detached(priority: .utility) {
            let saveResult = try self.lock.withLock {
                try Task.checkCancellation()
                var records = try self.loadSnapshotSummaryFilesLocked()
                let fileURL = self.snapshotURL(for: snapshot)
                let summarySnapshot = snapshot.summarized()
                if !self.hasAutomaticBaseline(for: snapshot, in: records.map(\.snapshot)) {
                    try self.writeSnapshot(snapshot, to: fileURL)
                    self.recordIndexEntryLocked(for: snapshot, summary: summarySnapshot, at: fileURL)
                    records.removeAll { $0.url == fileURL }
                    records.append((fileURL, summarySnapshot))
                }
                var warning: String?
                let cutoff = Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? Date()
                if days > 0 {
                    var removedNames: [String] = []
                    for record in records where record.snapshot.date < cutoff {
                        do {
                            try self.fileManager.removeItem(at: record.url)
                            self.snapshotURLsByID.removeValue(forKey: record.snapshot.id)
                            removedNames.append(record.url.lastPathComponent)
                            records.removeAll { $0.url == record.url }
                        } catch {
                            warning = error.localizedDescription
                            break
                        }
                    }
                    if !removedNames.isEmpty {
                        self.removeIndexEntriesLocked(fileNames: removedNames)
                    }
                }
                return SnapshotSaveResult(history: records.map(\.snapshot).sorted { $0.date > $1.date },
                                          cleanupWarning: warning)
            }
            Darwin.malloc_zone_pressure_relief(nil, 0)
            return saveResult
        }
        return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
    }
    
    // MARK: - Initialization
    
    /// 初始化存储服务
    /// - Parameters:
    ///   - appSupportDirectory: 可选的存储目录，测试可传入临时目录以避免污染真实数据
    ///   - fileManager: 文件管理器实例
    /// - Throws: 如果无法创建应用支持目录则抛出错误
    init(
        appSupportDirectory: URL? = nil,
        indexCacheURL: URL? = nil,
        fileManager: FileManager = .default
    ) throws {
        self.fileManager = fileManager
        
        if let appSupportDirectory {
            self.appSupportDirectory = appSupportDirectory
            self.indexCacheURL = indexCacheURL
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
            self.indexCacheURL = indexCacheURL ?? fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first?
                .appendingPathComponent("DiskHog", isDirectory: true)
                .appendingPathComponent("snapshot-index-v1.json")
        }
        
        // 配置 JSON 编码器和解码器（紧凑输出以显著缩小每日快照体积）
        self.encoder = JSONEncoder()
        self.encoder.dateEncodingStrategy = .iso8601
        self.encoder.outputFormatting = [.sortedKeys]
        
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
        try lock.withLock {
            let summaries = try loadSnapshotSummaryFilesLocked().map(\.snapshot)
            if snapshot.source != .manual, hasAutomaticBaseline(for: snapshot, in: summaries) { return }
            let fileURL = snapshotURL(for: snapshot)
            try writeSnapshot(snapshot, to: fileURL)
            recordIndexEntryLocked(for: snapshot, summary: snapshot.summarized(), at: fileURL)
        }
    }

    private func snapshotURL(for snapshot: DiskSnapshot) -> URL {
        appSupportDirectory.appendingPathComponent(snapshot.source == .manual ? "latest_manual.json" : generateFileName(for: snapshot.date))
    }

    private func hasAutomaticBaseline(for snapshot: DiskSnapshot, in history: [DiskSnapshot]) -> Bool {
        snapshot.source != .manual && history.contains {
            $0.source == .automatic && Calendar.current.isDate($0.date, inSameDayAs: snapshot.date)
        }
    }

    private func writeSnapshot(_ snapshot: DiskSnapshot, to fileURL: URL) throws {
        let fileName = fileURL.lastPathComponent
        Logger.shared.info("保存快照: \(fileName)")
        
        do {
            var encodedCount = 0
            try autoreleasepool {
                let data = try encoder.encode(snapshot)
                encodedCount = data.count
                try Task.checkCancellation()
                try data.write(to: fileURL, options: .atomic)
            }
            Logger.shared.info("快照保存成功: \(fileName), 大小: \(encodedCount) 字节")
        } catch is CancellationError {
            throw CancellationError()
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
        try lock.withLock { try loadSnapshotFiles().map(\.snapshot) }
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
                autoreleasepool {
                    do {
                        let data = try Data(contentsOf: fileURL, options: .mappedIfSafe)
                        let snapshot = try decoder.decode(DiskSnapshot.self, from: data)
                        snapshotURLsByID[snapshot.id] = fileURL
                        snapshots.append((fileURL, snapshot))
                    } catch let error as DecodingError {
                        Logger.shared.warning("无法解析快照文件 \(fileURL.lastPathComponent): \(error.localizedDescription)")
                    } catch {
                        Logger.shared.warning("无法加载快照文件 \(fileURL.lastPathComponent): \(error.localizedDescription)")
                    }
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
        lock.lock()
        defer { lock.unlock() }
        guard days > 0 else { return }
        
        let cutoffDate = Calendar.current.date(
            byAdding: .day,
            value: -days,
            to: Date()
        ) ?? Date()
        
        Logger.shared.info("删除 \(days) 天前的旧快照")
        
        do {
            let snapshots = try loadSnapshotSummaryFilesLocked()
            var deletedCount = 0
            var removedNames: [String] = []
            
            for record in snapshots {
                if record.snapshot.date < cutoffDate {
                    let fileURL = record.url
                    let fileName = fileURL.lastPathComponent
                    
                    do {
                        try fileManager.removeItem(at: fileURL)
                        snapshotURLsByID.removeValue(forKey: record.snapshot.id)
                        removedNames.append(fileName)
                        deletedCount += 1
                        Logger.shared.debug("删除旧快照: \(fileName)")
                    } catch {
                        Logger.shared.warning("无法删除快照文件 \(fileName): \(error.localizedDescription)")
                        throw error
                    }
                }
            }
            if !removedNames.isEmpty {
                removeIndexEntriesLocked(fileNames: removedNames)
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

    static func extractShallowEntrySizes(from snapshot: DiskSnapshot) -> [String: Int64] {
        guard let analysis = snapshot.analysis else { return [:] }
        let sortedRoots = analysis.scope.map(SpaceAttributionEngine.normalizePath).sorted { $0.count < $1.count }
        var sizes: [String: Int64] = [:]
        for entry in analysis.entries {
            switch entry.kind {
            case .application:
                sizes[entry.id] = entry.size
            case .directory:
                guard let rawPath = entry.directoryPath else {
                    sizes[entry.id] = entry.size
                    continue
                }
                let normalized = SpaceAttributionEngine.normalizePath(rawPath)
                if let containingRoot = Self.containingRoot(for: normalized, sortedRoots: sortedRoots) {
                    let depth = Self.relativeDepth(of: normalized, under: containingRoot)
                    if depth <= 3 || (depth == 4 && (normalized.contains("/Library/Application Support/") || normalized.contains("/Library/Caches/"))) {
                        sizes["directory:" + normalized] = entry.size
                    }
                } else {
                    sizes[entry.id] = entry.size
                }
            }
        }
        return sizes
    }

    private static func containingRoot(for path: String, sortedRoots: [String]) -> String? {
        var bestMatch: String?
        for root in sortedRoots where path == root || path.hasPrefix(root + "/") {
            if bestMatch == nil || root.count > bestMatch!.count {
                bestMatch = root
            }
        }
        return bestMatch
    }

    private static func relativeDepth(of path: String, under root: String) -> Int {
        guard path != root, path.hasPrefix(root + "/") else { return 0 }
        let suffix = path.dropFirst(root.count + 1)
        return suffix.utf8.reduce(1) { $0 + ($1 == 47 ? 1 : 0) }
    }

    private func fileMetadata(for fileURL: URL) -> (size: Int64, modifiedAt: TimeInterval)? {
        guard let attributes = try? fileManager.attributesOfItem(atPath: fileURL.path),
              let fileSize = (attributes[.size] as? NSNumber)?.int64Value,
              let modifiedDate = attributes[.modificationDate] as? Date else {
            return nil
        }
        return (fileSize, modifiedDate.timeIntervalSince1970)
    }

    private func readHeaderIndexLocked() -> [String: CachedSnapshotHeaderEntry] {
        guard let indexCacheURL else {
            return inMemoryIndex
        }
        return autoreleasepool {
            guard let data = try? Data(contentsOf: indexCacheURL, options: .mappedIfSafe),
                  let entries = try? decoder.decode([String: CachedSnapshotHeaderEntry].self, from: data) else {
                return [:]
            }
            return entries
        }
    }

    private func writeHeaderIndexLocked(_ entries: [String: CachedSnapshotHeaderEntry]) {
        guard let indexCacheURL else {
            inMemoryIndex = entries
            return
        }
        autoreleasepool {
            let parentDirectory = indexCacheURL.deletingLastPathComponent()
            try? fileManager.createDirectory(at: parentDirectory, withIntermediateDirectories: true)
            if let data = try? encoder.encode(entries) {
                try? data.write(to: indexCacheURL, options: .atomic)
            }
        }
    }

    private func readShallowIndexLocked() -> [String: CachedSnapshotShallowEntry] {
        guard let shallowCacheURL else { return [:] }
        return autoreleasepool {
            guard let data = try? Data(contentsOf: shallowCacheURL, options: .mappedIfSafe),
                  let entries = try? decoder.decode([String: CachedSnapshotShallowEntry].self, from: data) else {
                return [:]
            }
            return entries
        }
    }

    private func writeShallowIndexLocked(_ entries: [String: CachedSnapshotShallowEntry]) {
        guard let shallowCacheURL else { return }
        autoreleasepool {
            let parentDirectory = shallowCacheURL.deletingLastPathComponent()
            try? fileManager.createDirectory(at: parentDirectory, withIntermediateDirectories: true)
            if let data = try? encoder.encode(entries) {
                try? data.write(to: shallowCacheURL, options: .atomic)
            }
        }
    }

    private func recordIndexEntryLocked(for snapshot: DiskSnapshot, summary: DiskSnapshot, at fileURL: URL) {
        snapshotURLsByID[summary.id] = fileURL
        guard let metadata = fileMetadata(for: fileURL) else { return }
        let fileName = fileURL.lastPathComponent
        var currentHeaders = readHeaderIndexLocked()
        currentHeaders[fileName] = CachedSnapshotHeaderEntry(
            fileName: fileName,
            fileSize: metadata.size,
            modifiedAt: metadata.modifiedAt,
            summary: summary
        )
        writeHeaderIndexLocked(currentHeaders)
        if shallowCacheURL != nil {
            var currentShallow = readShallowIndexLocked()
            currentShallow[fileName] = CachedSnapshotShallowEntry(
                snapshotID: summary.id,
                fileSize: metadata.size,
                modifiedAt: metadata.modifiedAt,
                entrySizes: Self.extractShallowEntrySizes(from: snapshot)
            )
            writeShallowIndexLocked(currentShallow)
        }
    }

    private func removeIndexEntriesLocked(fileNames: [String]) {
        guard !fileNames.isEmpty else { return }
        var currentHeaders = readHeaderIndexLocked()
        var changed = false
        for fileName in fileNames where currentHeaders.removeValue(forKey: fileName) != nil {
            changed = true
        }
        if changed {
            writeHeaderIndexLocked(currentHeaders)
        }
        if shallowCacheURL != nil {
            var currentShallow = readShallowIndexLocked()
            var shallowChanged = false
            for fileName in fileNames where currentShallow.removeValue(forKey: fileName) != nil {
                shallowChanged = true
            }
            if shallowChanged {
                writeShallowIndexLocked(currentShallow)
            }
        }
    }

    private func loadSnapshotSummaryFilesLocked() throws -> [(url: URL, snapshot: DiskSnapshot)] {
        var summaries: [(url: URL, snapshot: DiskSnapshot)] = []
        do {
            let fileURLs = try fileManager.contentsOfDirectory(
                at: appSupportDirectory,
                includingPropertiesForKeys: nil,
                options: .skipsHiddenFiles
            )
            let jsonFiles = fileURLs.filter { $0.pathExtension == "json" }
            var currentIndex = readHeaderIndexLocked()
            var indexChanged = false
            var activeNames: Set<String> = []

            for fileURL in jsonFiles {
                autoreleasepool {
                    let fileName = fileURL.lastPathComponent
                    activeNames.insert(fileName)
                    let metadata = fileMetadata(for: fileURL)
                    if let metadata,
                       let cached = currentIndex[fileName],
                       cached.matches(fileSize: metadata.size, modifiedAt: metadata.modifiedAt) {
                        let summary = cached.normalizedSummary()
                        snapshotURLsByID[summary.id] = fileURL
                        summaries.append((fileURL, summary))
                        return
                    }
                    do {
                        let data = try Data(contentsOf: fileURL, options: .mappedIfSafe)
                        let payload = try decoder.decode(DiskSnapshotSummaryPayload.self, from: data)
                        let summary = payload.toSummarySnapshot()
                        snapshotURLsByID[summary.id] = fileURL
                        summaries.append((fileURL, summary))
                        if let metadata {
                            currentIndex[fileName] = CachedSnapshotHeaderEntry(
                                fileName: fileName,
                                fileSize: metadata.size,
                                modifiedAt: metadata.modifiedAt,
                                summary: summary
                            )
                            indexChanged = true
                        }
                    } catch let error as DecodingError {
                        Logger.shared.warning("无法解析快照文件 \(fileName): \(error.localizedDescription)")
                    } catch {
                        Logger.shared.warning("无法加载快照文件 \(fileName): \(error.localizedDescription)")
                    }
                }
            }

            for existingName in Array(currentIndex.keys) where !activeNames.contains(existingName) {
                currentIndex.removeValue(forKey: existingName)
                indexChanged = true
            }

            guard jsonFiles.isEmpty || !summaries.isEmpty else {
                throw DiskHogError.storageError(reason: "无法读取已有历史快照，请检查快照文件及目录权限。")
            }

            if indexChanged {
                writeHeaderIndexLocked(currentIndex)
            }

            summaries.sort { $0.snapshot.date > $1.snapshot.date }
            return summaries
        } catch let error as DiskHogError {
            throw error
        } catch {
            throw DiskHogError.storageError(reason: error.localizedDescription)
        }
    }

    private func loadFullSnapshotLocked(id: UUID) throws -> DiskSnapshot? {
        if let cachedURL = snapshotURLsByID[id], fileManager.fileExists(atPath: cachedURL.path) {
            if let decoded: DiskSnapshot = autoreleasepool(invoking: {
                guard let data = try? Data(contentsOf: cachedURL, options: .mappedIfSafe) else { return nil }
                return try? decoder.decode(DiskSnapshot.self, from: data)
            }), decoded.id == id {
                return decoded
            }
        }
        _ = try? loadSnapshotSummaryFilesLocked()
        guard let resolvedURL = snapshotURLsByID[id] else { return nil }
        return autoreleasepool {
            guard let data = try? Data(contentsOf: resolvedURL, options: .mappedIfSafe),
                  let decoded = try? decoder.decode(DiskSnapshot.self, from: data),
                  decoded.id == id else {
                return nil
            }
            return decoded
        }
    }

    private func loadShallowEntrySizesLocked(snapshotIDs: Set<UUID>) throws -> [UUID: [String: Int64]] {
        if snapshotIDs.contains(where: { snapshotURLsByID[$0] == nil }) {
            _ = try? loadSnapshotSummaryFilesLocked()
        }
        var currentShallow = readShallowIndexLocked()
        var indexChanged = false
        var result: [UUID: [String: Int64]] = [:]

        for targetID in snapshotIDs {
            try Task.checkCancellation()
            guard let fileURL = snapshotURLsByID[targetID] else { continue }
            let fileName = fileURL.lastPathComponent
            let metadata = fileMetadata(for: fileURL)
            if let metadata,
               let cached = currentShallow[fileName],
               cached.matches(snapshotID: targetID, fileSize: metadata.size, modifiedAt: metadata.modifiedAt) {
                result[targetID] = cached.entrySizes
                continue
            }
            autoreleasepool {
                guard let data = try? Data(contentsOf: fileURL, options: .mappedIfSafe),
                      let decoded = try? decoder.decode(DiskSnapshot.self, from: data),
                      decoded.id == targetID else {
                    return
                }
                let shallow = Self.extractShallowEntrySizes(from: decoded)
                result[targetID] = shallow
                if let metadata, shallowCacheURL != nil {
                    currentShallow[fileName] = CachedSnapshotShallowEntry(
                        snapshotID: targetID,
                        fileSize: metadata.size,
                        modifiedAt: metadata.modifiedAt,
                        entrySizes: shallow
                    )
                    indexChanged = true
                }
            }
        }

        if indexChanged {
            writeShallowIndexLocked(currentShallow)
        }
        return result
    }
}

final class InMemoryStorageService: SnapshotStoring {
    private var snapshots: [DiskSnapshot] = []

    func saveSnapshot(_ snapshot: DiskSnapshot) throws {
        if snapshot.source != .manual, snapshots.contains(where: {
            $0.source == .automatic && Calendar.current.isDate($0.date, inSameDayAs: snapshot.date)
        }) { return }
        snapshots.removeAll {
            if snapshot.source == .manual { return $0.source == .manual }
            return $0.source != .manual && Calendar.current.isDate($0.date, inSameDayAs: snapshot.date)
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
