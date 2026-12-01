//
//  SnapshotScheduler.swift
//  DiskHog
//
//  Created on 2025-11-18.
//

import Foundation
import AppKit

/// 负责管理每日快照的自动创建和清理
@MainActor
class SnapshotScheduler: ObservableObject {

    @Published private(set) var isScanning = false
    @Published private(set) var status = "等待每日记录"
    @Published private(set) var errorMessage: String?
    @Published private(set) var history: [DiskSnapshot] = []
    @Published private(set) var latestItems: [DiskItem] = []
    @Published private(set) var automaticEnabled = true
    @Published private(set) var includesSharedLibrary = false
    @Published private(set) var includesUserCaches = false

    func setIncludesSharedLibrary(_ enabled: Bool) {
        guard !isScanning else { return }
        includesSharedLibrary = enabled
        captureService?.includesSharedLibrary = enabled
        defaults?.set(enabled, forKey: "includeSharedLibrary")
        errorMessage = nil
        clearRetryBackoff()
        status = "扫描范围已更新，请点击“重新扫描目录”"
    }

    func setIncludesUserCaches(_ enabled: Bool) {
        guard !isScanning else { return }
        includesUserCaches = enabled
        captureService?.includesUserCaches = enabled
        defaults?.set(enabled, forKey: "includeUserDarwinCaches")
        errorMessage = nil
        clearRetryBackoff()
        status = "扫描范围已更新，请点击“重新扫描目录”"
    }
    let settings: RecordingSettings
    private let captureService: UsageCaptureService?
    private let defaults: UserDefaults?
    private let observesActivity: Bool
    private let now: () -> Date
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var retryAfter: Date?
    private var retryAfterDay: Date?
    private var sessionActive = true
    private var sleepStartedAt: Date?
    private var manualTask = false

    var latestSnapshot: DiskSnapshot? { history.first { $0.date <= now() } }

    deinit {
        timer?.invalidate()
        for (center, token) in observers { center.removeObserver(token) }
        snapshotTask?.cancel()
    }

    private var historyTask: Task<Void, Never>?
    private var historyRevision = 0
    private var cachedDashboard: UsagePreparedDashboard?
    private var cachedDashboardHistoryCount = -1

    var preparedDashboard: UsagePreparedDashboard? {
        guard let latest = latestSnapshot else {
            cachedDashboard = nil
            cachedDashboardHistoryCount = 0
            return nil
        }
        if let cached = cachedDashboard,
           cached.comparison.current.id == latest.id,
           cachedDashboardHistoryCount == history.count {
            return cached
        }
        let prepared = UsagePreparedDashboard.make(current: latest, history: history)
        cachedDashboard = prepared
        cachedDashboardHistoryCount = history.count
        return prepared
    }

    func reloadHistory() async {
        let revision = historyRevision
        do {
            let loaded = try await storageService.loadHistory()
            let currentNow = now()
            let prepared = await Task.detached(priority: .userInitiated) { () -> UsagePreparedDashboard? in
                guard !Task.isCancelled, let latest = loaded.first(where: { $0.date <= currentNow }) else { return nil }
                return UsagePreparedDashboard.make(current: latest, history: loaded)
            }.value
            guard revision == historyRevision, !Task.isCancelled else { return }
            cachedDashboard = prepared
            cachedDashboardHistoryCount = loaded.count
            history = loaded
        }
        catch { errorMessage = "无法读取历史记录：\(error.localizedDescription)" }
    }

    func setAutomaticEnabled(_ enabled: Bool) {
        automaticEnabled = enabled
        defaults?.set(enabled, forKey: "dailyRecordingEnabled")
        if !enabled {
            if !manualTask { snapshotTask?.cancel() }
            status = "自动记录已暂停"
        } else {
            clearRetryBackoff()
            checkNow()
        }
    }

    func scanNow() { requestScan(manual: true) }
    func cancelScan() {
        snapshotTask?.cancel()
        setRetryBackoff()
    }

    private func setRetryBackoff() {
        let current = now()
        retryAfter = current.addingTimeInterval(15 * 60)
        retryAfterDay = current
    }

    private func clearRetryBackoff() {
        retryAfter = nil
        retryAfterDay = nil
    }

    /// Activity-driven entry point, also used by deterministic scheduler tests.
    func handleActivity() {
        settings.refresh()
        let current = now()
        if let sleepStartedAt {
            guard current.timeIntervalSince(sleepStartedAt) >= 60 else { return }
            self.sleepStartedAt = nil
        }
        if let retryAfterDay, !Calendar.current.isDate(retryAfterDay, inSameDayAs: current) {
            clearRetryBackoff()
        }
        guard sessionActive, retryAfter.map({ current >= $0 }) ?? true else { return }
        checkNow()
    }

    private func observeActivity() {
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.sessionDidBecomeActiveNotification] {
            let token = workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.sessionActive = true
                    self?.sleepStartedAt = nil
                    self?.handleActivity()
                }
            }
            observers.append((workspace, token))
        }
        // Only actual system sleep or switching away from this user session suspends recording.
        // Display-only sleep (screensDidSleep) leaves the Mac awake and must not cancel or block daily baselines.
        let sleepToken = workspace.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.sleepStartedAt = self.now()
                self.snapshotTask?.cancel()
            }
        }
        observers.append((workspace, sleepToken))

        let resignToken = workspace.addObserver(forName: NSWorkspace.sessionDidResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.sessionActive = false
                self?.snapshotTask?.cancel()
            }
        }
        observers.append((workspace, resignToken))

        let activeToken = NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification,
                                                                 object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.sessionActive = true
                self?.sleepStartedAt = nil
                self?.handleActivity()
            }
        }
        observers.append((.default, activeToken))

        let dayChangedToken = NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged,
                                                                     object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.handleActivity() }
        }
        observers.append((.default, dayChangedToken))
    }

    // MARK: - Properties

    private let storageService: any SnapshotStoring
    private let scanService: any DiskScanning
    private let permissionManager: any PermissionManaging
    private var timer: Timer?
    private var hasStarted = false
    private(set) var snapshotTask: Task<Void, Never>?
    private var snapshotTaskID: UUID?

    /// 检查间隔（秒）- 每小时检查一次
    private let checkInterval: TimeInterval = 3600

    // MARK: - Initialization

    init(
        storageService: any SnapshotStoring,
        scanService: any DiskScanning,
        permissionManager: any PermissionManaging = PermissionManager.shared,
        captureService: UsageCaptureService? = nil,
        defaults: UserDefaults? = nil,
        observesActivity: Bool = false,
        settings: RecordingSettings? = nil,
        now: @escaping () -> Date = Date.init
    ) {
        self.captureService = captureService
        let sharedLibrary = defaults?.bool(forKey: "includeSharedLibrary") ?? captureService?.includesSharedLibrary ?? false
        self.includesSharedLibrary = sharedLibrary
        captureService?.includesSharedLibrary = sharedLibrary
        let userCaches = defaults?.bool(forKey: "includeUserDarwinCaches") ?? captureService?.includesUserCaches ?? false
        self.includesUserCaches = userCaches
        captureService?.includesUserCaches = userCaches
        self.defaults = defaults
        self.observesActivity = observesActivity
        self.now = now
        self.settings = settings ?? RecordingSettings()
        self.automaticEnabled = defaults?.object(forKey: "dailyRecordingEnabled") as? Bool ?? true
        self.storageService = storageService
        self.scanService = scanService
        self.permissionManager = permissionManager
    }

    // MARK: - Public Methods

    /// 启动快照调度器
    func start(createImmediately: Bool = false) {
        guard !hasStarted else {
            Logger.shared.debug("快照调度器已启动，跳过重复启动")
            return
        }

        hasStarted = true
        historyTask = Task { await reloadHistory() }
        if observesActivity { observeActivity() }
        Logger.shared.info("快照调度器已启动")

        if createImmediately {
            checkNow()
        }

        // Production checks the date each minute; scans only when the day lacks a baseline.
        let interval = observesActivity ? 60 : checkInterval
        let scheduledTimer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.handleActivity()
            }
        }
        scheduledTimer.tolerance = min(10, interval * 0.1)
        RunLoop.main.add(scheduledTimer, forMode: .common)
        timer = scheduledTimer
    }

    /// 停止快照调度器
    func stop() {
        for (center, token) in observers { center.removeObserver(token) }
        observers.removeAll()
        timer?.invalidate()
        timer = nil
        hasStarted = false
        sessionActive = true
        sleepStartedAt = nil
        historyTask?.cancel()
        historyTask = nil
        historyRevision += 1
        snapshotTask?.cancel()
        snapshotTask = nil
        snapshotTaskID = nil
        isScanning = false
    }

    /// 合并同一轮中的检查请求，避免慢速扫描与下一次定时检查重叠。
    func checkNow() {
        guard hasStarted, automaticEnabled else { return }
        requestScan(manual: false)
    }

    private func requestScan(manual: Bool) {
        guard snapshotTask == nil else { return }
        manualTask = manual
        let taskID = UUID()
        snapshotTaskID = taskID
        snapshotTask = Task { [weak self] in
            guard let self else { return }
            defer {
                // 停止再启动后，旧任务不能清除新任务的引用。
                if self.snapshotTaskID == taskID {
                    self.isScanning = false
                    self.snapshotTask = nil
                    self.snapshotTaskID = nil
                }
            }
            await self.checkAndCreateSnapshot(manual: manual, taskID: taskID)
        }
    }

    // MARK: - Private Methods

    /// 检查是否需要创建今日快照，如果需要则创建
    private func checkAndCreateSnapshot(manual: Bool, taskID: UUID) async {
        await historyTask?.value
        guard !Task.isCancelled, permissionManager.hasFullDiskAccess() else {
            status = "需要完全磁盘访问权限"
            Logger.shared.info("未检测到完全磁盘访问权限，跳过每日快照")
            return
        }

        do {
            guard try manual || shouldCreateSnapshot() else {
                status = "今日已记录"
                Logger.shared.info("今日快照已存在，跳过创建")
                return
            }
            Logger.shared.info("开始创建每日快照")
            let activity = ProcessInfo.processInfo.beginActivity(
                options: .userInitiatedAllowingIdleSystemSleep,
                reason: "DiskHog daily disk usage snapshot"
            )
            defer { ProcessInfo.processInfo.endActivity(activity) }

            errorMessage = nil
            isScanning = true
            status = "正在扫描"
            let startedAt = now()
            var snapshot: DiskSnapshot
            var items: [DiskItem] = []
            if let captureService {
                let capture = try await captureService.capture(startedAt: startedAt) { status = "正在扫描：" + $0 }
                snapshot = capture.snapshot
                snapshot.source = manual ? .manual : .automatic
                items = capture.items
            } else {
                snapshot = try await createDailySnapshot()
            }
            try Task.checkCancellation()
            // 前台扫描可能已在等待期间写入今日快照，权限也可能被撤销。
            guard permissionManager.hasFullDiskAccess() else {
                throw DiskHogError.scanFailed(reason: "扫描期间权限已变化，未保存历史")
            }
            guard Calendar.current.isDate(startedAt, inSameDayAs: now()) else {
                clearRetryBackoff()
                status = "已跨日，等待重新建立今日记录"
                Logger.shared.info("扫描跨越日期边界，未写入旧日快照，等待建立今日记录")
                return
            }
            guard try manual || shouldCreateSnapshot() else { await reloadHistory(); return }

            // Keep encoding, disk I/O and retention off the main actor.
            status = "正在保存记录"
            historyRevision += 1
            let result = try await storageService.saveAndPrune(snapshot, olderThan: 90)
            let currentNow = now()
            let prepared = await Task.detached(priority: .userInitiated) { () -> UsagePreparedDashboard? in
                guard !Task.isCancelled, let latest = result.history.first(where: { $0.date <= currentNow }) else { return nil }
                return UsagePreparedDashboard.make(current: latest, history: result.history)
            }.value
            guard snapshotTaskID == taskID else { return }
            historyRevision += 1
            cachedDashboard = prepared
            cachedDashboardHistoryCount = result.history.count
            history = result.history
            latestItems = items
            status = manual ? "手动扫描已更新 · 每日基准保持不变" : "今日已记录"
            clearRetryBackoff()
            errorMessage = result.cleanupWarning.map { "记录已保存，但旧记录清理失败：" + $0 }
            Logger.shared.info("每日快照创建成功")

        } catch is CancellationError {
            guard snapshotTaskID == taskID else { return }
            status = "扫描已取消，保留上次完整结果"
            Logger.shared.info("每日快照扫描已取消")
        } catch {
            guard snapshotTaskID == taskID else { return }
            errorMessage = error.localizedDescription
            status = "未完成记录 · 15 分钟后重试"
            setRetryBackoff()
            Logger.shared.error("创建每日快照失败: \(error.localizedDescription)")
        }
    }

    /// 检查是否需要创建今日快照
    /// - Returns: 如果今日还没有快照则返回 true
    private func shouldCreateSnapshot() throws -> Bool {
        // Production owns every writer. Avoid decoding 90 detailed JSON records every minute.
        // The legacy injected-scanner path still reloads to observe its independent foreground writer.
        let records = captureService == nil ? try storageService.loadSnapshots() : history
        return !(records.contains {
            Calendar.current.isDate($0.date, inSameDayAs: now()) &&
                (captureService == nil ? $0.source != .manual : $0.source == .automatic)
        })
    }

    /// 创建每日快照
    /// - Returns: 新创建的磁盘快照
    private func createDailySnapshot() async throws -> DiskSnapshot {
        // 获取磁盘信息
        let fileManager = FileManager.default
        let homeDirectory = fileManager.homeDirectoryForCurrentUser

        // 获取磁盘总大小和可用空间
        let attributes = try fileManager.attributesOfFileSystem(forPath: homeDirectory.path)
        let totalSize = attributes[.systemSize] as? Int64 ?? 0
        let freeSize = attributes[.systemFreeSize] as? Int64 ?? 0

        // 扫描顶级项目
        let topLevelItems = scanService.getTopLevelItems()
        var allItems: [DiskItem] = []
        var skippedPaths: [String] = []
        var failedItems: [String] = []

        // 扫描每个顶级项目（目录限制深度为 3 以提高性能）
        for itemURL in topLevelItems {
            do {
                try Task.checkCancellation()
                let report = try await scanService.scanDirectoryWithReport(
                    at: itemURL,
                    maxDepth: 3,
                    useCache: true
                )
                allItems.append(report.item)
                skippedPaths.append(contentsOf: report.skippedPaths)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                Logger.shared.warning("扫描项目失败 \(itemURL.path): \(error.localizedDescription)")
                failedItems.append(itemURL.lastPathComponent)
                continue
            }
        }

        try Task.checkCancellation()
        guard !allItems.isEmpty else {
            throw DiskHogError.scanFailed(reason: "每日快照扫描没有获得任何可用项目")
        }

        guard failedItems.isEmpty && skippedPaths.isEmpty else {
            throw DiskHogError.scanFailed(
                reason: "每日快照扫描不完整，失败项目 \(failedItems.count) 个，跳过项目 \(skippedPaths.count) 个"
            )
        }

        // 按大小排序并取前 20 个
        let topItems = Array(allItems.sorted { $0.size > $1.size }.prefix(20))

        // 创建快照
        return DiskSnapshot(
            date: Date(),
            totalSize: totalSize,
            availableSize: freeSize,
            topItems: topItems
        )
    }
}
