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
    @Published private(set) var scanDiagnostics: ScanDiagnostics?
    private var errorTaskID: UUID?

    var errorDiagnostics: ScanDiagnostics? {
        guard let errorTaskID, scanDiagnostics?.taskID == errorTaskID else { return nil }
        return scanDiagnostics
    }

    private func setError(_ message: String?, taskID: UUID? = nil) {
        errorTaskID = message == nil ? nil : taskID
        errorMessage = message
    }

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
        setError(nil)
        clearRetryBackoff()
        status = "扫描范围已更新，请点击“扫描”"
    }

    func setIncludesUserCaches(_ enabled: Bool) {
        guard !isScanning else { return }
        includesUserCaches = enabled
        captureService?.includesUserCaches = enabled
        defaults?.set(enabled, forKey: "includeUserDarwinCaches")
        setError(nil)
        clearRetryBackoff()
        status = "扫描范围已更新，请点击“扫描”"
    }
    let growthAlerts: GrowthAlerts
    let settings: RecordingSettings
    private let captureService: UsageCaptureService?
    private let defaults: UserDefaults?
    private let observesActivity: Bool
    private let now: () -> Date
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private static let failureBackoffSchedule: [(delay: TimeInterval, label: String)] = [
        (15 * 60, "15 分钟后重试"),
        (60 * 60, "1 小时后重试"),
        (4 * 60 * 60, "4 小时后重试")
    ]
    private var retryAfter: Date?
    private var retryAfterDay: Date?
    private var consecutiveFailuresToday = 0
    private var retryExhaustedToday = false
    private var sessionActive = true
    private var sleepStartedAt: Date?
    private var manualTask = false

    var menuStatusTooltip: String {
        (!automaticEnabled && !isScanning) ? "自动记录已暂停" : status
    }

    var compactMenuStatus: String {
        if isScanning {
            if status == "正在读取磁盘容量" { return "读取容量…" }
            if status == "正在分析磁盘用量" { return "正在分析…" }
            if status == "正在保存记录" { return "正在保存…" }
            return "正在扫描…"
        }
        if let errorMessage {
            if status.hasPrefix("扫描已取消") { return "扫描已取消" }
            if errorMessage.hasPrefix("记录已保存，但旧记录清理失败") { return "清理失败" }
            return "记录未完成"
        }
        if !automaticEnabled {
            return "已暂停"
        }
        if status == "需要完全磁盘访问权限" { return "需磁盘权限" }
        if status.hasPrefix("手动扫描已更新") { return "手动已更新" }
        if status.hasPrefix("扫描范围已更新") { return "范围已更新" }
        if status.hasPrefix("已跨日") { return "等待今日记录" }
        return status
    }

    var menuErrorGuidance: String {
        let prefix = "未完成记录 · "
        if automaticEnabled, status.hasPrefix(prefix) {
            return "打开空间分析查看原因 · " + String(status.dropFirst(prefix.count))
        }
        return "打开空间分析查看详细原因"
    }

    var latestSnapshot: DiskSnapshot? { history.first { $0.date <= now() } }

    deinit {
        timer?.invalidate()
        for (center, token) in observers { center.removeObserver(token) }
        snapshotTask?.cancel()
    }

    private var historyTask: Task<Void, Never>?
    private var historyRevision = 0

    var snapshotStorage: any SnapshotStoring {
        storageService
    }

    var preparedDashboard: UsagePreparedDashboard? {
        guard let latest = latestSnapshot else { return nil }
        if latest.isSummaryOnly || history.contains(where: \.isSummaryOnly),
           let fullRecords = try? storageService.loadSnapshots(),
           let fullLatest = fullRecords.first(where: { $0.id == latest.id }) {
            return UsagePreparedDashboard.make(current: fullLatest, history: fullRecords)
        }
        return UsagePreparedDashboard.make(current: latest, history: history)
    }

    func reloadHistory() async {
        let revision = historyRevision
        do {
            let loaded = try await storageService.loadHistory()
            guard revision == historyRevision, !Task.isCancelled else { return }
            history = loaded
        }
        catch {
            guard revision == historyRevision, !Task.isCancelled else { return }
            setError("无法读取历史记录：\(error.localizedDescription)")
        }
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
        setCancelBackoff()
    }

    private func setCancelBackoff() {
        let current = now()
        retryAfter = current.addingTimeInterval(15 * 60)
        retryAfterDay = current
    }

    private func recordFailureBackoff() -> String {
        let current = now()
        if let retryAfterDay, !Calendar.current.isDate(retryAfterDay, inSameDayAs: current) {
            consecutiveFailuresToday = 0
            retryExhaustedToday = false
        }
        consecutiveFailuresToday += 1
        retryAfterDay = current
        if consecutiveFailuresToday <= Self.failureBackoffSchedule.count {
            let step = Self.failureBackoffSchedule[consecutiveFailuresToday - 1]
            retryAfter = current.addingTimeInterval(step.delay)
            retryExhaustedToday = false
            return "未完成记录 · \(step.label)"
        }
        retryAfter = nil
        retryExhaustedToday = true
        return "未完成记录 · 今日暂停自动重试"
    }

    private func clearRetryBackoff() {
        retryAfter = nil
        retryAfterDay = nil
        consecutiveFailuresToday = 0
        retryExhaustedToday = false
    }

    /// Activity-driven entry point, also used by deterministic scheduler tests.
    func handleActivity() {
        settings.refresh()
        let current = now()
        if let sleepStartedAt {
            guard current.timeIntervalSince(sleepStartedAt) >= 60 else { return }
            self.sleepStartedAt = nil
        }
        guard sessionActive else { return }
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
        self.growthAlerts = GrowthAlerts(defaults: defaults)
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
        if let id = snapshotTaskID, scanDiagnostics?.taskID == id {
            recordCancellation(taskID: id)
        }
        snapshotTask = nil
        snapshotTaskID = nil
        isScanning = false
    }

    /// 合并同一轮中的检查请求，避免慢速扫描与下一次定时检查重叠。
    func checkNow() {
        guard hasStarted, automaticEnabled else { return }
        let current = now()
        if let retryAfterDay, !Calendar.current.isDate(retryAfterDay, inSameDayAs: current) {
            clearRetryBackoff()
        }
        guard !retryExhaustedToday else { return }
        guard retryAfter.map({ current >= $0 }) ?? true else { return }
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

    private func receive(_ event: UsageCaptureEvent, taskID: UUID, startedAt: Date, source: DiskSnapshot.Source) {
        guard snapshotTaskID == taskID else { return }
        switch event {
        case .started(let paths):
            scanDiagnostics = ScanDiagnostics(taskID: taskID, startedAt: startedAt, source: source,
                                              phase: .scanning, roots: paths.map { ScanRootDiagnostic(path: $0) })
        case .root(let index, let rootStatus):
            guard scanDiagnostics?.taskID == taskID else { return }
            scanDiagnostics?.roots[index].status = rootStatus
            if rootStatus == .scanning, let path = scanDiagnostics?.roots[index].path {
                status = "正在扫描：" + path
            }
        case .readingCapacity:
            setPhase(.readingCapacity, taskID: taskID)
            status = "正在读取磁盘容量"
        case .analyzing:
            setPhase(.analyzing, taskID: taskID)
            status = "正在分析磁盘用量"
        }
    }

    private func setPhase(_ phase: ScanPhase, taskID: UUID) {
        guard scanDiagnostics?.taskID == taskID else { return }
        scanDiagnostics?.phase = phase
    }

    private func recordCancellation(taskID: UUID) {
        status = "扫描已取消，保留上次完整结果"
        guard var diagnostics = scanDiagnostics, diagnostics.taskID == taskID else { return }
        if let index = diagnostics.roots.firstIndex(where: { $0.status == .scanning }) {
            diagnostics.roots[index].status = .cancelled
        }
        diagnostics.phase = .cancelled
        scanDiagnostics = diagnostics
        setError(status, taskID: taskID)
    }

    /// 检查是否需要创建今日快照，如果需要则创建
    private func checkAndCreateSnapshot(manual: Bool, taskID: UUID) async {
        await historyTask?.value
        guard snapshotTaskID == taskID else { return }
        if Task.isCancelled {
            recordCancellation(taskID: taskID)
            return
        }
        guard permissionManager.hasFullDiskAccess() else {
            if errorDiagnostics != nil { setError(nil) }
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

            setError(nil)
            isScanning = true
            status = "正在扫描"
            let startedAt = now()
            var snapshot: DiskSnapshot
            if let captureService {
                let capture = try await captureService.capture(startedAt: startedAt) { event in
                    receive(event, taskID: taskID, startedAt: startedAt, source: manual ? .manual : .automatic)
                }
                snapshot = capture.snapshot
                snapshot.source = manual ? .manual : .automatic
            } else {
                snapshot = try await createDailySnapshot()
            }
            try Task.checkCancellation()
            // 前台扫描可能已在等待期间写入今日快照，权限也可能被撤销。
            setPhase(.verifyingPermission, taskID: taskID)
            guard permissionManager.hasFullDiskAccess() else {
                throw DiskHogError.scanFailed(reason: "扫描期间权限已变化，未保存历史")
            }
            guard Calendar.current.isDate(startedAt, inSameDayAs: now()) else {
                clearRetryBackoff()
                setPhase(.crossedDay, taskID: taskID)
                status = "已跨日，等待重新建立今日记录"
                Logger.shared.info("扫描跨越日期边界，未写入旧日快照，等待建立今日记录")
                return
            }
            setPhase(.checkingBaseline, taskID: taskID)
            guard try manual || shouldCreateSnapshot() else {
                status = "今日已记录"
                await reloadHistory()
                return
            }

            // Keep encoding, disk I/O and retention off the main actor.
            setPhase(.saving, taskID: taskID)
            status = "正在保存记录"
            historyRevision += 1
            let result = try await storageService.saveAndPrune(snapshot, olderThan: 90)
            guard snapshotTaskID == taskID else { return }
            historyRevision += 1
            history = result.history
            latestItems = []
            status = manual ? "手动扫描已更新 · 每日基准保持不变" : "今日已记录"
            clearRetryBackoff()
            setPhase(result.cleanupWarning == nil ? .saved : .cleanup, taskID: taskID)
            setError(result.cleanupWarning.map { "记录已保存，但旧记录清理失败：" + $0 }, taskID: taskID)
            Logger.shared.info("每日快照创建成功")
            if !manual && !Task.isCancelled {
                await growthAlerts.evaluate(saved: snapshot, history: result.history, storage: storageService)
            }

        } catch {
            guard snapshotTaskID == taskID else { return }
            if Task.isCancelled || error is CancellationError {
                recordCancellation(taskID: taskID)
                Logger.shared.info("每日快照扫描已取消")
                return
            }
            if let diagnostics = scanDiagnostics, diagnostics.taskID == taskID {
                let message: String
                if case DiskHogError.scanFailed(let reason) = error {
                    message = reason
                } else {
                    message = error.localizedDescription
                }
                setError("\(diagnostics.phase.rawValue)失败：\(message)", taskID: taskID)
            } else {
                setError(error.localizedDescription)
            }
            status = recordFailureBackoff()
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
