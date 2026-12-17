import SwiftUI
import AppKit
import Combine

private final class WeakWindowRef {
    weak var window: NSWindow?
}

// SwiftUI can keep both the analysis window and the menu panel mounted while closed.
private struct CapacityWindowObserver: NSViewRepresentable {
    let capacity: VolumeCapacityMonitor
    var onResolveWindow: ((NSWindow?) -> Void)? = nil
    var onWindowOpenChange: ((Bool) -> Void)? = nil

    func makeNSView(context: Context) -> ObserverView {
        ObserverView(
            capacity: capacity,
            onResolveWindow: onResolveWindow,
            onWindowOpenChange: onWindowOpenChange
        )
    }

    func updateNSView(_ nsView: ObserverView, context: Context) {
        nsView.onResolveWindow = onResolveWindow
        nsView.onWindowOpenChange = onWindowOpenChange
    }

    final class ObserverView: NSView {
        let capacity: VolumeCapacityMonitor
        var onResolveWindow: ((NSWindow?) -> Void)?
        var onWindowOpenChange: ((Bool) -> Void)?
        private var observers = Set<AnyCancellable>()
        private var polling: AnyCancellable?

        init(
            capacity: VolumeCapacityMonitor,
            onResolveWindow: ((NSWindow?) -> Void)?,
            onWindowOpenChange: ((Bool) -> Void)?
        ) {
            self.capacity = capacity
            self.onResolveWindow = onResolveWindow
            self.onWindowOpenChange = onWindowOpenChange
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            onResolveWindow?(window)
            observers.removeAll()
            polling = nil
            guard let window else {
                onWindowOpenChange?(false)
                return
            }
            let center = NotificationCenter.default
            center.publisher(for: NSWindow.didChangeOcclusionStateNotification, object: window)
                .sink { [weak self] _ in self?.updateVisibility() }
                .store(in: &observers)
            center.publisher(for: NSWindow.didBecomeKeyNotification, object: window)
                .sink { [weak self] _ in
                    self?.onWindowOpenChange?(true)
                    self?.capacity.refresh()
                }
                .store(in: &observers)
            center.publisher(for: NSWindow.willCloseNotification, object: window)
                .sink { [weak self] _ in
                    self?.polling = nil
                    self?.onWindowOpenChange?(false)
                }
                .store(in: &observers)
            NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
                .receive(on: RunLoop.main)
                .sink { [weak self] _ in
                    if self?.window?.occlusionState.contains(.visible) == true { self?.capacity.refresh() }
                }
                .store(in: &observers)
            updateVisibility()
        }

        private func updateVisibility() {
            guard window?.occlusionState.contains(.visible) == true else {
                polling = nil
                return
            }
            onWindowOpenChange?(true)
            guard polling == nil else { return }
            capacity.refresh()
            polling = Timer.publish(every: 30, tolerance: 2, on: .main, in: .common).autoconnect()
                .sink { [weak self] _ in self?.capacity.refresh() }
        }
    }
}

struct GrowthWorkspace: View {
    @ObservedObject var recording: SnapshotScheduler
    let capacity: VolumeCapacityMonitor
    @StateObject private var insights = SpaceInsightsCoordinator()
    @State private var tab: Int
    @State private var focusedTreePath: String?

    init(recording: SnapshotScheduler, capacity: VolumeCapacityMonitor, initialTab: Int = 0) {
        self.capacity = capacity
        self.recording = recording
        _tab = State(initialValue: initialTab)
    }

    private func syncInsights() {
        insights.update(
            current: recording.latestSnapshot,
            history: recording.history,
            storage: recording.snapshotStorage
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            // Unified Modern Header & Navigation Bar
            HStack(spacing: 14) {
                // Brand
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color(red: 0.08, green: 0.55, blue: 1.0), Color(red: 0.0, green: 0.36, blue: 0.86)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 34, height: 34)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
                            )
                        Image(systemName: "externaldrive.fill")
                            .font(.system(size: 15.5, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .accessibilityHidden(true)

                    Text("DiskHog")
                        .font(.system(size: 16.5, weight: .bold, design: .rounded))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .contentShape(Rectangle())
                .help("DiskHog · 每天自动追踪目录大小变化，精准定位磁盘空间去向")

                Spacer(minLength: 8)

                // Center Navigation Pill Switcher
                HStack(spacing: 4) {
                    GrowthNavTabButton(
                        title: "概览",
                        icon: "chart.xyaxis.line",
                        accessibilityID: "空间变化",
                        tooltip: "空间变化概览：容量对账、历史趋势与占用增长排行",
                        isSelected: tab == 0
                    ) {
                        tab = 0
                    }
                    GrowthNavTabButton(
                        title: "目录",
                        icon: "list.bullet.indent",
                        accessibilityID: "目录浏览",
                        tooltip: "目录变化树：逐层展开目录结构，定位具体子目录增减",
                        isSelected: tab == 1
                    ) {
                        tab = 1
                    }
                    GrowthNavTabButton(
                        title: "设置",
                        icon: "gearshape.fill",
                        accessibilityID: "设置",
                        tooltip: "采集与范围设置：管理每日自动记录、登录启动与扫描目录",
                        isSelected: tab == 2
                    ) {
                        tab = 2
                    }
                }
                .padding(4)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )

                Spacer(minLength: 8)

                GrowthAlertInbox(alerts: recording.growthAlerts)

                if insights.pinnedSnapshot == nil {
                    Button {
                        Task { await insights.pinCurrent(storage: recording.snapshotStorage) }
                    } label: {
                        Label(insights.isPinning ? "读取中" : "固定起点", systemImage: "pin")
                            .fixedSize()
                    }
                    .disabled(insights.report?.current.analysis == nil || insights.isComputing ||
                              insights.isPinning || recording.isScanning)
                    .help("固定当前显示的扫描记录。安装或构建后再次扫描，即可对比前后变化。关闭分析窗口会清除起点。")
                    .accessibilityIdentifier("growthPin")
                }

                // Right Scan Action
                HStack(spacing: 8) {
                    if recording.isScanning {
                        ProgressView()
                            .controlSize(.small)
                    }
                    Button {
                        if GrowthSampleData.simulatesManualScan {
                            GrowthSampleData.saveManualSample(recording.snapshotStorage, after: true)
                            Task { await recording.reloadHistory() }
                        } else if recording.isScanning {
                            recording.cancelScan()
                        } else {
                            capacity.refresh()
                            recording.scanNow()
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: recording.isScanning ? "xmark.circle.fill" : "arrow.clockwise")
                                .font(.system(size: 12, weight: .semibold))
                                .accessibilityHidden(true)
                            Text(recording.isScanning ? "停止" : "扫描")
                                .font(.system(size: 13, weight: .semibold))
                                .lineLimit(1)
                        }
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                    }
                    .buttonStyle(GrowthHeaderActionButtonStyle(isCancel: recording.isScanning))
                    .disabled(insights.isPinning || (AppEnvironment.isUITesting && !GrowthSampleData.simulatesManualScan))
                    .help(recording.isScanning ? "取消当前正在进行的目录扫描" : "立即重新扫描配置目录（手动扫描不会覆盖每日自动基准）")
                    .accessibilityIdentifier("growthScanButton")
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(Color(nsColor: .windowBackgroundColor))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("growthHeader")

            Divider()

            if let pinned = insights.pinnedSnapshot {
                PinnedComparisonBar(insights: insights, pinned: pinned)
            }
            if let error = insights.comparisonError {
                HStack {
                    Text(error).foregroundStyle(.orange)
                    Button("重试") {
                        if insights.report == nil {
                            syncInsights()
                        } else {
                            Task { await insights.pinCurrent(storage: recording.snapshotStorage) }
                        }
                    }
                    .disabled(insights.isComputing || insights.isPinning)
                }
                .padding(8)
            }

            Group {
                switch tab {
                case 1:
                    GrowthDirectoryBrowser(
                        recording: recording,
                        insights: insights,
                        focusedTreePath: $focusedTreePath
                    )
                case 2:
                    RecordingSettingsView(recording: recording, settings: recording.settings)
                default:
                    GrowthOverview(
                        recording: recording,
                        capacity: capacity,
                        insights: insights,
                        onRevealInTree: { path in
                            focusedTreePath = path
                            tab = 1
                        }
                    )
                }
            }
            .environmentObject(recording.growthAlerts)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()

            // Status Footer Bar
            HStack(spacing: 8) {
                Circle()
                    .fill(recording.errorMessage != nil ? Color.orange : (recording.automaticEnabled ? Color.green : Color.secondary))
                    .frame(width: 7, height: 7)
                    .accessibilityHidden(true)
                Image(systemName: recording.automaticEnabled ? "clock.badge.checkmark" : "pause.circle")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Text((AppEnvironment.isUITesting ? "示例数据 · " : "") + (recording.automaticEnabled ? recording.status : "自动记录已暂停"))
                    .lineLimit(1)
                    .help(recording.status)
                Spacer()
                HStack(spacing: 5) {
                    Image(systemName: "lock.shield")
                        .font(.system(size: 10))
                        .accessibilityHidden(true)
                    Text("本地 · 90 天")
                        .lineLimit(1)
                }
                .help("所有历史快照仅保存在本机，自动保留最近 90 天")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 24)
            .padding(.vertical, 10)
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .background(
            CapacityWindowObserver(capacity: capacity) { _ in
            } onWindowOpenChange: { isOpen in
                insights.setWindowOpen(
                    isOpen,
                    current: recording.latestSnapshot,
                    history: recording.history,
                    storage: recording.snapshotStorage
                )
            }
        )
        .onAppear {
            insights.setWindowOpen(
                true,
                current: recording.latestSnapshot,
                history: recording.history,
                storage: recording.snapshotStorage
            )
        }
        .onChange(of: recording.isScanning) { scanning in
            if !scanning { capacity.refresh() }
        }
        .onChange(of: recording.history.count) { _ in
            syncInsights()
        }
        .onChange(of: recording.latestSnapshot?.id) { _ in
            syncInsights()
        }
        .onChange(of: insights.window) { _ in
            syncInsights()
        }
        .frame(minWidth: 780, idealWidth: 1020, minHeight: 600, idealHeight: 840)
        .task {
            if recording.history.isEmpty {
                await recording.reloadHistory()
            }
            syncInsights()
            recording.settings.refresh()
        }
    }
}

private struct PinnedComparisonBar: View {
    @ObservedObject var insights: SpaceInsightsCoordinator
    let pinned: DiskSnapshot

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "pin.fill").foregroundStyle(Color.accentColor).accessibilityHidden(true)
            Text("起点 " + pinned.date.formatted(date: .numeric, time: .standard))
                .fontWeight(.medium)
                .monospacedDigit()
            if insights.window != .pinned {
                Button("与起点对比") { insights.window = .pinned }
                    .accessibilityIdentifier("growthResumePin")
            } else if insights.isComputing || insights.report?.window != .pinned {
                Text(insights.comparisonError == nil ? "正在读取记录…" : "对比不可用")
            } else if let report = insights.report {
                if report.current.id == pinned.id {
                    Text("操作完成后点击「扫描」。关闭窗口会清除起点。")
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("growthPinWaiting")
                } else if let delta = report.scannedNetDelta {
                    Text("→ " + report.current.date.formatted(date: .numeric, time: .standard))
                        .monospacedDigit()
                    Text("目录净变 " + growthDelta(delta))
                        .fontWeight(.semibold)
                        .foregroundStyle(delta > 0 ? Color.orange : delta < 0 ? Color.green : Color.secondary)
                        .accessibilityIdentifier("growthPinDelta")
                } else {
                    Text(report.current.date <= pinned.date ? "请在起点时间之后重新扫描。" : "磁盘卷、扫描范围或计量口径不同，无法对比。")
                        .foregroundStyle(.orange)
                        .accessibilityIdentifier("growthPinUnavailable")
                }
            }
            Spacer(minLength: 0)
            Button("清除起点") { insights.clearPin() }
                .accessibilityIdentifier("growthClearPin")
        }
        .font(.callout)
        .controlSize(.small)
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(Color.accentColor.opacity(0.08))
    }
}

private struct GrowthNavTabButton: View {
    let title: String
    let icon: String
    let accessibilityID: String
    let tooltip: String
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                    .accessibilityHidden(true)
                Text(title)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)
            }
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(isSelected ? Color.white : (isHovered ? Color.primary : Color.secondary))
            .padding(.horizontal, 13)
            .padding(.vertical, 6)
            .background(
                Group {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color(red: 0.08, green: 0.55, blue: 1.0), Color(red: 0.02, green: 0.44, blue: 0.94)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .shadow(color: Color.accentColor.opacity(0.28), radius: 4, y: 1)
                    } else if isHovered {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.primary.opacity(0.06))
                    }
                }
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(tooltip)
        .accessibilityLabel(accessibilityID)
        .accessibilityIdentifier(accessibilityID)
    }
}

private struct GrowthHeaderActionButtonStyle: ButtonStyle {
    let isCancel: Bool
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        let baseColor: Color = isCancel ? .orange : .accentColor
        return configuration.label
            .foregroundStyle(!isEnabled ? Color.secondary.opacity(0.5) : (isCancel ? Color.orange : Color.white))
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(
                        !isEnabled
                            ? AnyShapeStyle(Color.primary.opacity(0.06))
                            : (isCancel
                                ? AnyShapeStyle(baseColor.opacity(configuration.isPressed ? 0.24 : (isHovered ? 0.18 : 0.14)))
                                : AnyShapeStyle(
                                    LinearGradient(
                                        colors: [
                                            Color(red: 0.10, green: 0.56, blue: 1.0).opacity(configuration.isPressed ? 0.85 : (isHovered ? 0.95 : 1.0)),
                                            Color(red: 0.02, green: 0.42, blue: 0.92).opacity(configuration.isPressed ? 0.85 : (isHovered ? 0.95 : 1.0))
                                        ],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                ))
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(
                        !isEnabled ? Color.primary.opacity(0.08) : (isCancel ? Color.orange.opacity(0.35) : Color.white.opacity(0.18)),
                        lineWidth: 1
                    )
            )
            .onHover { isHovered = $0 }
    }
}

struct MenuRecordingSummary: View {
    @ObservedObject var recording: SnapshotScheduler
    @ObservedObject var capacity: VolumeCapacityMonitor
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss
    @State private var menuWindowRef = WeakWindowRef()

    private func openAnalysisWindow() {
        let popupWindow = menuWindowRef.window
        dismiss()
        openWindow(id: "analysis")
        DispatchQueue.main.async {
            if let popupWindow, popupWindow.isVisible {
                popupWindow.close()
            }
            NSApplication.shared.activate(ignoringOtherApps: true)
            if let analysisWindow = NSApplication.shared.windows.first(where: {
                $0.identifier?.rawValue == "analysis" || $0.title == "DiskHog 空间变化"
            }) {
                analysisWindow.makeKeyAndOrderFront(nil)
            }
        }
    }

    private var statusColor: Color {
        if recording.errorMessage != nil { return .orange }
        if !recording.automaticEnabled { return .secondary }
        return .green
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color(red: 0.08, green: 0.55, blue: 1.0), Color(red: 0.0, green: 0.38, blue: 0.88)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 26, height: 26)
                    Image(systemName: "externaldrive.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .accessibilityHidden(true)

                Text("DiskHog · 空间变化")
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

                Spacer(minLength: 4)

                HStack(spacing: 5) {
                    if recording.isScanning {
                        ProgressView()
                            .controlSize(.mini)
                    } else {
                        Circle()
                            .fill(statusColor)
                            .frame(width: 6, height: 6)
                            .accessibilityHidden(true)
                    }
                    Text(recording.compactMenuStatus)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.primary.opacity(0.06), in: Capsule())
                .help(recording.menuStatusTooltip)
            }

            // Capacity Hero Card
            VStack(alignment: .leading, spacing: 10) {
                if let latest = capacity.latest {
                    let available = latest.important ?? latest.free
                    let used = latest.used
                    let ratio = latest.usedRatio

                    HStack(alignment: .firstTextBaseline) {
                        Text("\(latest.important == nil ? "实际空闲" : "当前可用") \(growthBytes(available))")
                            .accessibilityIdentifier("menuCapacity")
                            .font(.system(size: 21, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Spacer()
                        Text("已用 \(Int(round(ratio * 100)))%")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }

                    VStack(spacing: 5) {
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(Color.primary.opacity(0.10))
                                Capsule()
                                    .fill(
                                        ratio > 0.85
                                            ? AnyShapeStyle(Color.orange.gradient)
                                            : AnyShapeStyle(Color.accentColor.gradient)
                                    )
                                    .frame(width: max(8, geo.size.width * ratio))
                            }
                        }
                        .frame(height: 7)
                        .accessibilityHidden(true)

                        HStack {
                            Text("已用 \(growthBytes(used))")
                            Spacer(minLength: 4)
                            if latest.important != nil {
                                Text("空闲 \(growthBytes(latest.free)) · 共 \(growthBytes(latest.total))")
                            } else {
                                Text("共 \(growthBytes(latest.total))")
                            }
                        }
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .lineLimit(1)
                    }
                }
                Text(capacity.updateDescription)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let snapshot = recording.latestSnapshot {
                    Text("上次目录扫描 \(growthTimestamp(snapshot.date))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            )

            if let errorMessage = recording.errorMessage {
                HStack(alignment: .top, spacing: 7) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .padding(.top, 2)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(errorMessage)
                            .font(.caption.weight(.medium))
                            .lineLimit(2)
                        Text(recording.menuErrorGuidance)
                            .font(.system(size: 11))
                            .foregroundStyle(.orange.opacity(0.85))
                            .lineLimit(1)
                    }
                }
                .foregroundStyle(.orange)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.orange.opacity(0.12))
                )
                .help(errorMessage)
            }

            MenuGrowthAlerts(alerts: recording.growthAlerts)

            // Primary CTA Button
            Button {
                openAnalysisWindow()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chart.xyaxis.line")
                        .font(.system(size: 13, weight: .semibold))
                        .accessibilityHidden(true)
                    Text("打开空间分析")
                        .font(.system(size: 13, weight: .semibold))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 2)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .accessibilityIdentifier("openGrowthAnalysis")

            // Daily Automatic Recording Row
            HStack(spacing: 8) {
                Image(systemName: "clock.badge.checkmark")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .frame(width: 18, alignment: .center)
                    .accessibilityHidden(true)
                Text("每天自动记录")
                    .font(.system(size: 13))
                Spacer()
                Toggle("每天自动记录", isOn: Binding(get: { recording.automaticEnabled }, set: recording.setAutomaticEnabled))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
            }
            .padding(.top, 2)
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 10)
        .frame(width: 316, alignment: .leading)
        .background(CapacityWindowObserver(capacity: capacity) { window in
            menuWindowRef.window = window
        })
        .task {
            if recording.history.isEmpty {
                await recording.reloadHistory()
            }
        }
    }
}

/// Deterministic samples use the same production views, storage and comparison code.
enum GrowthSampleData {
    /// Exercise the normal capture and error presentation without reading the user's disk.
    @MainActor static func makePartialScan(storage: any SnapshotStoring) -> SnapshotScheduler {
        let roots = ["/Users/demo", "/Applications", "/Library"].map { URL(fileURLWithPath: $0) }
        let scanner = PartialScanSample()
        return SnapshotScheduler(storageService: storage, scanService: scanner,
                                 permissionManager: SamplePermission(),
                                 captureService: UsageCaptureService(scanner: scanner, home: roots[0], roots: roots))
    }

    private final class SamplePermission: PermissionManaging {
        func hasFullDiskAccess() -> Bool { true }
        func isFirstLaunch() -> Bool { false }
        func markFirstLaunchCompleted() {}
    }

    private final class PartialScanSample: DiskScanService {
        override func scanDirectoryWithReport(
            at url: URL, maxDepth: Int, hotspotMaxDepth: Int?, hotspotMinSize: Int64,
            includeFiles: Bool, useCache: Bool
        ) async throws -> DiskScanReport {
            let item = DiskItem(name: url.lastPathComponent, path: url, size: 0,
                                isDirectory: true, lastModified: Date())
            let skipped = url.path == "/Applications" ? (1...4).map { "/Applications/Sample-\($0).app" } : []
            return DiskScanReport(item: item, skippedPaths: skipped)
        }
    }

    static var simulatesManualScan: Bool {
        AppEnvironment.isUITesting && ProcessInfo.processInfo.arguments.contains("--ui-testing-growth-pin")
    }

    @MainActor static func saveManualSample(_ storage: any SnapshotStoring, after: Bool) {
        guard storage is InMemoryStorageService else { return }
        let date = Date().addingTimeInterval(after ? 0 : -600)
        let size: Int64 = after ? 3_000_000_000 : 1_000_000_000
        let path = "/Users/demo/Build"
        let entry = UsageEntry(id: "directory:" + path, name: "Build", kind: .directory, size: size,
                               locations: [.init(path: path, size: size, reason: "目录汇总")])
        let analysis = UsageAnalysis(version: 1, volumeID: "demo", scope: ["/Users/demo"],
                                     metric: "allocated-bytes-v3-depth5-same-device", startedAt: date, entries: [entry])
        try? storage.saveSnapshot(DiskSnapshot(date: date, totalSize: 512_000_000_000,
                                              availableSize: 100_000_000_000 - size, topItems: [],
                                              source: .manual, analysis: analysis))
    }

    @MainActor static func seed(_ storage: any SnapshotStoring) {
        if simulatesManualScan {
            saveManualSample(storage, after: false)
            return
        }
        if ProcessInfo.processInfo.arguments.contains("--ui-testing-growth-projects") {
            seedProjectHistory(storage)
            return
        }
        for day in [-2, -1, 0] {
            let date = Calendar.current.date(byAdding: .day, value: day, to: Date())!
            let size = Int64(5 + day) * 1_000_000_000
            let path = "/Users/demo/Library/Containers/com.example.editor"
            let cachePath = "/Users/demo/Library/Containers/com.example.cache"
            let cacheSize: Int64 = [50_000_000, 100_000_000, 200_000_000][day + 2]
            let entries = [
                UsageEntry(id: "application:com.example.editor", name: "示例编辑器", kind: .application,
                           size: size, locations: [.init(path: path, size: size, reason: "应用标识匹配 · Containers")]),
                UsageEntry(id: "directory:" + path, name: "com.example.editor", kind: .directory,
                           size: size, locations: [.init(path: path, size: size, reason: "目录汇总")]),
                UsageEntry(id: "application:com.example.cache", name: "示例缓存", kind: .application,
                           size: cacheSize, locations: [.init(path: cachePath, size: cacheSize, reason: "应用标识匹配 · Containers")]),
                UsageEntry(id: "directory:" + cachePath, name: "com.example.cache", kind: .directory,
                           size: cacheSize, locations: [.init(path: cachePath, size: cacheSize, reason: "目录汇总")])
            ]
            let analysis = UsageAnalysis(version: 1, volumeID: "demo", scope: ["/Users/demo", "/Applications", "/Library"],
                                         metric: "logical-bytes-v1-depth5", startedAt: date, entries: entries)
            try? storage.saveSnapshot(DiskSnapshot(date: date, totalSize: 512_000_000_000, availableSize: 180_000_000_000 - size - cacheSize,
                                                   topItems: [], source: .automatic, analysis: analysis))
        }
    }

    @MainActor private static func seedProjectHistory(_ storage: any SnapshotStoring) {
        let home = "/Users/demo"
        let xcode = home + "/Library/Developer/Xcode"
        let root = xcode + "/DerivedData"
        let projects = [root + "/Demo-abc": home + "/Demo.xcodeproj",
                        root + "/Client-xyz": home + "/Client.xcworkspace"]
        let now = Date()
        for day in 0...10 {
            let date = now.addingTimeInterval(Double(day - 10) * 86_400)
            let bytes = Int64(day + 1) * 1_000_000_000
            let sizes = [xcode: bytes + 3_000_000_000, root: bytes + 3_000_000_000,
                         root + "/Demo-abc": bytes, root + "/Client-xyz": 2_000_000_000,
                         root + "/Caches": 1_000_000_000,
                         home + "/Build": day >= 9 ? 4_000_000_000 : 1_000_000_000]
            let entries = sizes.map { path, size in
                UsageEntry(id: "directory:" + path, name: URL(fileURLWithPath: path).lastPathComponent,
                           kind: .directory, size: size, locations: [.init(path: path, size: size, reason: "目录汇总")])
            }.sorted { $0.id < $1.id }
            let analysis = UsageAnalysis(version: 1, volumeID: "demo", scope: [home],
                                         metric: "allocated-bytes-v3-depth5-same-device", startedAt: date,
                                         entries: entries, derivedDataWorkspaces: projects)
            try? storage.saveSnapshot(DiskSnapshot(date: date, totalSize: 512_000_000_000,
                                                   availableSize: 36_000_000_000 - bytes,
                                                   topItems: [], source: .automatic, analysis: analysis))
        }
    }
}
