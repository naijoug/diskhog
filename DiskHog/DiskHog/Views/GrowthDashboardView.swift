import SwiftUI
import Charts
import AppKit

struct GrowthWorkspace: View {
    @ObservedObject var recording: SnapshotScheduler
    @State private var tab: Int

    init(recording: SnapshotScheduler, initialTab: Int = 0) {
        self.recording = recording
        _tab = State(initialValue: initialTab)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Unified Modern Header & Navigation Bar
            HStack(spacing: 16) {
                // Brand
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color(red: 0.08, green: 0.55, blue: 1.0), Color(red: 0.0, green: 0.36, blue: 0.86)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 38, height: 38)
                            .overlay(
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
                            )
                        Image(systemName: "externaldrive.fill")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("DiskHog")
                            .font(.system(size: 17, weight: .bold, design: .rounded))
                        Text("每天知道空间花在哪里")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                // Center Navigation Pill Switcher
                HStack(spacing: 4) {
                    GrowthNavTabButton(title: "空间变化", icon: "chart.xyaxis.line", isSelected: tab == 0) {
                        tab = 0
                    }
                    GrowthNavTabButton(title: "目录浏览", icon: "folder.fill", isSelected: tab == 1) {
                        tab = 1
                    }
                    GrowthNavTabButton(title: "设置", icon: "gearshape.fill", isSelected: tab == 2) {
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

                Spacer()

                // Right Scan Action
                HStack(spacing: 10) {
                    if recording.isScanning {
                        ProgressView()
                            .controlSize(.small)
                    }
                    Button {
                        if recording.isScanning { recording.cancelScan() } else { recording.scanNow() }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: recording.isScanning ? "xmark.circle.fill" : "arrow.clockwise")
                                .font(.system(size: 12, weight: .semibold))
                                .accessibilityHidden(true)
                            Text(recording.isScanning ? "取消扫描" : "扫描现在")
                                .font(.system(size: 13, weight: .semibold))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                    }
                    .buttonStyle(GrowthHeaderActionButtonStyle(isCancel: recording.isScanning))
                    .disabled(AppEnvironment.isUITesting)
                    .accessibilityIdentifier("growthScanButton")
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
            .background(Color(nsColor: .windowBackgroundColor))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("growthHeader")

            Divider()

            Group {
                switch tab {
                case 1:
                    GrowthDirectoryBrowser(recording: recording)
                case 2:
                    RecordingSettingsView(recording: recording, settings: recording.settings)
                default:
                    GrowthOverview(recording: recording)
                }
            }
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
                    Text("本地历史 · 保留 90 天")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 24)
            .padding(.vertical, 10)
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .frame(minWidth: 760, idealWidth: 960, minHeight: 580, idealHeight: 820)
        .task {
            if recording.history.isEmpty {
                await recording.reloadHistory()
            }
            recording.settings.refresh()
        }
    }
}

private struct GrowthNavTabButton: View {
    let title: String
    let icon: String
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                    .accessibilityHidden(true)
                Text(title)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
            }
            .foregroundStyle(isSelected ? Color.white : (isHovered ? Color.primary : Color.secondary))
            .padding(.horizontal, 14)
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
        .accessibilityLabel(title)
        .accessibilityIdentifier(title)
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
    @Environment(\.openWindow) private var openWindow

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
                    Text(recording.status)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.primary.opacity(0.06), in: Capsule())
            }

            // Capacity Hero Card
            VStack(alignment: .leading, spacing: 10) {
                if let latest = recording.latestSnapshot {
                    let available = latest.availableForImportantUsage ?? latest.availableSize
                    let used = max(0, latest.totalSize - latest.availableSize)
                    let ratio = latest.totalSize > 0
                        ? min(1.0, max(0.0, Double(used) / Double(latest.totalSize)))
                        : 0.0

                    HStack(alignment: .firstTextBaseline) {
                        Text("可用 \(growthBytes(available))")
                            .font(.system(size: 21, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Spacer()
                        if latest.totalSize > 0 {
                            Text("已用 \(Int(round(ratio * 100)))%")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }

                    if latest.totalSize > 0 {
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
                                Spacer()
                                if latest.availableForImportantUsage != nil {
                                    Text("实际空闲 \(growthBytes(latest.availableSize)) · 共 \(growthBytes(latest.totalSize))")
                                } else {
                                    Text("共 \(growthBytes(latest.totalSize))")
                                }
                            }
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                        }
                    }

                    Divider()
                        .opacity(0.5)

                    HStack(spacing: 5) {
                        Image(systemName: "clock")
                            .font(.system(size: 10))
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                        Text("上次扫描 \(latest.date.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                } else {
                    HStack(spacing: 10) {
                        Image(systemName: "externaldrive.badge.timemachine")
                            .font(.system(size: 18))
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        Text("还没有完整记录")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .padding(.vertical, 4)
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

            if recording.errorMessage != nil {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .accessibilityHidden(true)
                    Text("记录未完成，请打开空间分析查看原因")
                        .font(.caption)
                }
                .foregroundStyle(.orange)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.orange.opacity(0.12))
                )
            }

            // Primary CTA Button
            Button {
                openWindow(id: "analysis")
                NSApplication.shared.activate(ignoringOtherApps: true)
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
        .task {
            if recording.history.isEmpty {
                await recording.reloadHistory()
            }
        }
    }
}

private struct GrowthOverview: View {
    @ObservedObject var recording: SnapshotScheduler
    @State private var days = 30
    @State private var kind: UsageEntry.Kind = .application
    @State private var sort = 0
    @State private var search = ""
    @State private var selected: UsageChange?

    private func computeTimeline(volumeID: String?) -> [DiskSnapshot] {
        let cutoff = Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? .distantPast
        let now = Date()
        return recording.history.filter {
            $0.source != .manual && $0.date >= cutoff && $0.date <= now &&
                ($0.analysis?.volumeID == volumeID || $0.analysis == nil)
        }.sorted { $0.date < $1.date }
    }

    private func computeTrendDomain(_ timeline: [DiskSnapshot]) -> ClosedRange<Double> {
        let values = timeline.map { Double($0.totalSize - $0.availableSize) / 1_000_000_000 }
        let minimum = values.min() ?? 0
        let maximum = values.max() ?? 1
        let padding = max(1, (maximum - minimum) * 0.15)
        return max(0, minimum - padding)...(maximum + padding)
    }

    var body: some View {
        let dashboard = recording.preparedDashboard
        let comparison = dashboard?.comparison

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Status Banners
                if let message = recording.errorMessage {
                    HStack(spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                            .accessibilityHidden(true)
                        Text(message)
                            .font(.callout)
                            .foregroundStyle(.orange)
                            .textSelection(.enabled)
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.orange.opacity(0.10))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.orange.opacity(0.25), lineWidth: 1)
                    )
                    .accessibilityIdentifier("growthError")
                }

                if !recording.settings.loginEnabled {
                    HStack(spacing: 10) {
                        Image(systemName: "info.circle.fill")
                            .foregroundStyle(Color.accentColor)
                            .accessibilityHidden(true)
                        Text("要在每天使用电脑时自动记录，请在设置中开启“登录时启动”。")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.accentColor.opacity(0.07))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.accentColor.opacity(0.18), lineWidth: 1)
                    )
                }

                if let dashboard, let comparison {
                    let timeline = computeTimeline(volumeID: comparison.current.analysis?.volumeID)
                    let domain = computeTrendDomain(timeline)
                    let filteredRows = dashboard.rows(kind: kind, sort: sort, search: search)
                    let maxSize = kind == .application ? dashboard.maxAppSize : dashboard.maxDirSize

                    if comparison.current.analysis?.metric.hasPrefix("logical") == true {
                        HStack(spacing: 10) {
                            Image(systemName: "info.circle.fill")
                                .foregroundStyle(.orange)
                                .accessibilityHidden(true)
                            Text("旧口径：逻辑大小可能高估虚拟磁盘占用，请扫描现在更新。")
                                .font(.callout)
                                .foregroundStyle(.orange)
                            Spacer()
                        }
                        .padding(12)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.orange.opacity(0.10))
                        )
                    }

                    // 1. Overview Metric Cards
                    overviewCards(comparison)

                    // 2. Disk Usage Trend Card
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(alignment: .center) {
                            HStack(spacing: 10) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(Color.accentColor.opacity(0.14))
                                        .frame(width: 32, height: 32)
                                    Image(systemName: "chart.xyaxis.line")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(Color.accentColor)
                                }
                                .accessibilityHidden(true)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text("磁盘使用趋势")
                                        .font(.system(size: 15, weight: .semibold))
                                    Text("每日基准 · 空缺日期未采集数据")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            HStack(spacing: 4) {
                                ForEach([7, 30, 90], id: \.self) { range in
                                    GrowthChipButton(
                                        title: "\(range) 天",
                                        isSelected: days == range
                                    ) {
                                        days = range
                                    }
                                }
                            }
                            .padding(3)
                            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        }

                        Chart(timeline) { snapshot in
                            let usedGB = Double(snapshot.totalSize - snapshot.availableSize) / 1_000_000_000
                            AreaMark(x: .value("日期", snapshot.date), yStart: .value("基线", domain.lowerBound), yEnd: .value("已用 GB", usedGB))
                                .foregroundStyle(
                                    LinearGradient(
                                        colors: [Color.accentColor.opacity(0.24), Color.accentColor.opacity(0.0)],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                            LineMark(x: .value("日期", snapshot.date), y: .value("已用 GB", usedGB))
                                .foregroundStyle(Color.accentColor)
                                .lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                            PointMark(x: .value("日期", snapshot.date), y: .value("已用 GB", usedGB))
                                .foregroundStyle(Color.accentColor)
                                .symbolSize(36)
                        }
                        .frame(height: 132)
                        .chartYAxisLabel("GB")
                        .chartYScale(domain: domain)
                        .chartXScale(range: .plotDimension(padding: 18))
                        .chartXAxis {
                            AxisMarks(values: .stride(by: .day, count: growthDayStride(timeline.map(\.date)))) { _ in
                                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
                                    .foregroundStyle(Color.primary.opacity(0.12))
                                AxisValueLabel(format: .dateTime.month(.twoDigits).day(.twoDigits))
                            }
                        }
                        .chartYAxis {
                            AxisMarks { _ in
                                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                                    .foregroundStyle(Color.primary.opacity(0.08))
                                AxisValueLabel()
                            }
                        }
                        .accessibilityIdentifier("growthTrendChart")

                        HStack(spacing: 6) {
                            Image(systemName: comparison.current.source == .manual ? "hand.tap" : "checkmark.seal.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(Color.accentColor)
                                .accessibilityHidden(true)
                            Text(comparison.current.source == .manual ? "当前显示手动结果；每日趋势仍使用自动基准。" : "当前显示每日自动基准。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("采集于 \(comparison.current.date.formatted(date: .abbreviated, time: .shortened))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(16)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color(nsColor: .controlBackgroundColor))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                    )

                    // 3. Space Changes Detail Card
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .center) {
                            HStack(spacing: 10) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(Color.accentColor.opacity(0.14))
                                        .frame(width: 32, height: 32)
                                    Image(systemName: "square.stack.3d.up.fill")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(Color.accentColor)
                                }
                                .accessibilityHidden(true)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text("空间变化明细")
                                        .font(.system(size: 15, weight: .semibold))
                                    if let previous = comparison.previous {
                                        Text("相比 \(previous.date.formatted(date: .abbreviated, time: .shortened)) · 本次 \(comparison.current.date.formatted(date: .abbreviated, time: .shortened))")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            Spacer()
                            HStack(spacing: 4) {
                                GrowthChipButton(title: "应用", icon: "square.grid.2x2.fill", isSelected: kind == .application) {
                                    kind = .application
                                }
                                GrowthChipButton(title: "目录", icon: "folder.fill", isSelected: kind == .directory) {
                                    kind = .directory
                                }
                            }
                            .padding(3)
                            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .accessibilityElement(children: .contain)
                            .accessibilityIdentifier("growthKindPicker")
                        }

                        if comparison.current.analysis == nil {
                            Text("这份旧记录只有总量。完成新扫描后可开始积累应用与目录分析。")
                                .foregroundStyle(.secondary)
                                .padding(.vertical, 12)
                        } else {
                            if comparison.previous == nil {
                                HStack(spacing: 8) {
                                    Image(systemName: "flag.checkered")
                                        .foregroundStyle(Color.accentColor)
                                        .accessibilityHidden(true)
                                    Text("基准已建立 · 下一次有效日记录后显示增长。旧数据或不同范围不能直接比较。")
                                        .font(.callout)
                                        .foregroundStyle(.secondary)
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .accessibilityIdentifier("growthBaselineNotice")
                            }

                            // Filter & Search Toolbar
                            HStack(spacing: 12) {
                                HStack(spacing: 4) {
                                    GrowthChipButton(title: "增长最多", icon: "arrow.up.right", isSelected: sort == 0) {
                                        sort = 0
                                    }
                                    GrowthChipButton(title: "占用最大", icon: "internaldrive", isSelected: sort == 1) {
                                        sort = 1
                                    }
                                    GrowthChipButton(title: "释放最多", icon: "arrow.down.right", isSelected: sort == 2) {
                                        sort = 2
                                    }
                                }
                                .padding(3)
                                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 9, style: .continuous))

                                Spacer()

                                GrowthSearchBar(placeholder: "搜索应用或路径", text: $search)
                                    .frame(maxWidth: 260)
                            }

                            if kind == .directory {
                                Text("目录包含子目录占用，各行不能相加。未归属应用的数据也可在这里查找。")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Divider().opacity(0.6)

                            if filteredRows.isEmpty {
                                VStack(spacing: 10) {
                                    Image(systemName: sort == 0 ? "checkmark.circle" : "magnifyingglass")
                                        .font(.system(size: 26))
                                        .foregroundStyle(.secondary)
                                        .accessibilityHidden(true)
                                    Text("没有符合条件的项目。可切换到“占用最大”或“目录”。")
                                        .font(.callout)
                                        .foregroundStyle(.secondary)
                                    if sort != 1 {
                                        Button("切换到“占用最大”") {
                                            sort = 1
                                        }
                                        .buttonStyle(.bordered)
                                        .controlSize(.small)
                                    }
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 28)
                            } else {
                                LazyVStack(spacing: 2) {
                                    ForEach(Array(filteredRows.prefix(100))) { row in
                                        GrowthEntryRowButton(
                                            row: row,
                                            kind: kind,
                                            maxSize: maxSize,
                                            accessibilityID: "growthRow.\(row.entry.name)"
                                        ) {
                                            selected = row
                                        }
                                    }
                                }

                                if filteredRows.count > 100 {
                                    Text("显示前 100 项（共 \(filteredRows.count) 项）；搜索可定位更多目录。")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .padding(.top, 4)
                                }
                            }
                        }
                    }
                    .padding(16)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color(nsColor: .controlBackgroundColor))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                    )

                    // Scope & Methodology Footer Note
                    if let analysis = comparison.current.analysis {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(analysis.metric.hasPrefix("allocated") ? "按文件已分配空间统计；共享块可能重叠，目录元数据未单独计入。" : "旧记录采用逻辑大小，稀疏虚拟磁盘可能明显高估实际占用；请扫描现在更新。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text("扫描范围：\(analysis.scope.joined(separator: "、"))\n目录统计与卷级已用空间口径不同。系统保护区、其他用户和外接盘未纳入本次范围。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }
                        .padding(.horizontal, 4)
                    }
                } else {
                    VStack(spacing: 14) {
                        ZStack {
                            Circle()
                                .fill(Color.accentColor.opacity(0.12))
                                .frame(width: 72, height: 72)
                            Image(systemName: "chart.bar.xaxis")
                                .font(.system(size: 32, weight: .semibold))
                                .foregroundStyle(Color.accentColor)
                        }
                        Text("开始记录空间变化")
                            .font(.title2.bold())
                        Text("完成第一次扫描建立基准；下一次有效日记录后，就能看到哪些应用和目录增长了。")
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 420)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 80)
                    .accessibilityIdentifier("growthEmptyState")
                }
            }
            .padding(20)
        }
        .sheet(item: $selected) { row in
            UsageDetailView(row: row, history: recording.history, current: comparison?.current)
        }
    }

    private func overviewCards(_ comparison: UsageComparison) -> some View {
        let used = max(0, comparison.current.totalSize - comparison.current.availableSize)
        let total = max(1, comparison.current.totalSize)
        let usedRatio = min(1.0, max(0.0, Double(used) / Double(total)))
        let available = comparison.current.availableForImportantUsage ?? comparison.current.availableSize
        let netDelta: Int64? = comparison.previous.map {
            ($0.availableSize - comparison.current.availableSize) + (comparison.current.totalSize - $0.totalSize)
        }
        let deltaColor: Color = {
            guard let netDelta else { return .secondary }
            if netDelta > 0 { return .orange }
            if netDelta < 0 { return .green }
            return .secondary
        }()
        let deltaIcon: String = {
            guard let netDelta else { return "clock.arrow.circlepath" }
            if netDelta > 0 { return "arrow.up.right.circle.fill" }
            if netDelta < 0 { return "arrow.down.right.circle.fill" }
            return "equal.circle.fill"
        }()

        return HStack(spacing: 14) {
            // Card 1: Used Space
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.primary.opacity(0.08))
                            .frame(width: 26, height: 26)
                        Image(systemName: "internaldrive.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.primary)
                    }
                    .accessibilityHidden(true)
                    Text("已用（含可回收）")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                }

                Text(growthBytes(used))
                    .font(.system(size: 25, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                    .monospacedDigit()

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.primary.opacity(0.10))
                        Capsule()
                            .fill(usedRatio > 0.85 ? AnyShapeStyle(Color.orange.gradient) : AnyShapeStyle(Color.accentColor.gradient))
                            .frame(width: max(6, geo.size.width * usedRatio))
                    }
                }
                .frame(height: 5)
                .accessibilityHidden(true)

                Text("已用 \(Int(round(usedRatio * 100)))% · 共 \(growthBytes(comparison.current.totalSize))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(16)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            )

            // Card 2: Available Space
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.accentColor.opacity(0.14))
                            .frame(width: 26, height: 26)
                        Image(systemName: "externaldrive.fill.badge.checkmark")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.accentColor)
                    }
                    .accessibilityHidden(true)
                    Text(comparison.current.availableForImportantUsage == nil ? "实际空闲" : "可用（含可回收）")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                }

                Text(growthBytes(available))
                    .font(.system(size: 25, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.accentColor)
                    .monospacedDigit()

                Spacer(minLength: 0)

                Text("实际空闲 \(growthBytes(comparison.current.availableSize)) · 可用空间包含 macOS 可回收容量，不能与已用空间直接相加。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(16)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            )

            // Card 3: Net Change
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(deltaColor.opacity(0.14))
                            .frame(width: 26, height: 26)
                        Image(systemName: deltaIcon)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(deltaColor)
                    }
                    .accessibilityHidden(true)
                    Text("相比上次净变化")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                }

                Text(netDelta.map(growthDelta) ?? "等待下次记录")
                    .font(.system(size: 25, weight: .bold, design: .rounded))
                    .foregroundStyle(deltaColor)
                    .monospacedDigit()

                Spacer(minLength: 0)

                if let prev = comparison.previous {
                    Text("对比 \(prev.date.formatted(date: .abbreviated, time: .shortened)) 基准")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("下次有效日记录后计算净变化")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(16)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            )
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct GrowthChipButton: View {
    let title: String
    var icon: String? = nil
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 11, weight: .semibold))
                        .accessibilityHidden(true)
                }
                Text(title)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
            }
            .foregroundStyle(isSelected ? Color.white : (isHovered ? Color.primary : Color.secondary))
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background(
                Group {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.accentColor)
                    } else if isHovered {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.primary.opacity(0.06))
                    }
                }
            )
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel(title)
    }
}

private struct GrowthSearchBar: View {
    let placeholder: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("清除搜索")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.10), lineWidth: 1)
        )
    }
}

private struct GrowthEntryRowButton: View {
    let row: UsageChange
    let kind: UsageEntry.Kind
    let maxSize: Int64
    var accessibilityID: String? = nil
    let action: () -> Void
    @State private var isHovered = false

    private var ratio: Double {
        guard maxSize > 0 else { return 0 }
        return min(1.0, max(0.0, Double(row.entry.size) / Double(maxSize)))
    }

    private var deltaText: String {
        row.delta.map(growthDelta) ?? "基准"
    }

    private var deltaForeground: Color {
        guard let delta = row.delta else { return .secondary }
        if delta > 0 { return .orange }
        if delta < 0 { return .green }
        return .secondary
    }

    private var deltaBackground: Color {
        guard let delta = row.delta else { return Color.primary.opacity(0.06) }
        if delta > 0 { return Color.orange.opacity(0.14) }
        if delta < 0 { return Color.green.opacity(0.14) }
        return Color.primary.opacity(0.06)
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                GrowthEntryIconView(entry: row.entry, kind: kind, size: 34)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(row.entry.name)
                            .font(.system(size: 13.5, weight: .semibold))
                            .lineLimit(1)
                        if kind == .application, row.entry.locations.count > 1 {
                            Text("\(row.entry.locations.count) 处目录")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(Color.primary.opacity(0.06), in: Capsule())
                        }
                    }

                    Text(row.entry.locations.first?.path ?? "")
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                Spacer(minLength: 12)

                // Relative size mini bar + Byte count
                VStack(alignment: .trailing, spacing: 5) {
                    Text(growthBytes(row.entry.size))
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .monospacedDigit()

                    GeometryReader { geo in
                        ZStack(alignment: .trailing) {
                            Capsule().fill(Color.primary.opacity(0.08))
                            Capsule()
                                .fill(kind == .application ? Color.accentColor.opacity(0.75) : Color.cyan.opacity(0.75))
                                .frame(width: max(4, geo.size.width * ratio))
                        }
                    }
                    .frame(width: 64, height: 4)
                    .accessibilityHidden(true)
                }

                // Delta Pill Badge
                Text(deltaText)
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(deltaForeground)
                    .monospacedDigit()
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(deltaBackground, in: Capsule())
                    .frame(width: 104, alignment: .trailing)

                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isHovered ? Color.primary.opacity(0.05) : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .modifier(OptionalAccessibilityID(id: accessibilityID))
    }
}

@MainActor
private enum AppIconCache {
    private static var cache: [String: NSImage?] = [:]

    static func icon(for entry: UsageEntry) -> NSImage? {
        guard entry.kind == .application else { return nil }
        if let cached = cache[entry.id] {
            return cached
        }
        if let bundleLoc = entry.locations.first(where: { $0.path.hasSuffix(".app") }),
           FileManager.default.fileExists(atPath: bundleLoc.path) {
            let image = NSWorkspace.shared.icon(forFile: bundleLoc.path)
            cache[entry.id] = image
            return image
        }
        if entry.id.hasPrefix("application:") {
            let bundleID = String(entry.id.dropFirst("application:".count))
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
                let image = NSWorkspace.shared.icon(forFile: url.path)
                cache[entry.id] = image
                return image
            }
        }
        cache[entry.id] = nil
        return nil
    }
}

private struct GrowthEntryIconView: View {
    let entry: UsageEntry
    let kind: UsageEntry.Kind
    let size: CGFloat

    var body: some View {
        if kind == .application, let nsImage = AppIconCache.icon(for: entry) {
            Image(nsImage: nsImage)
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                    .fill(kind == .application ? Color.accentColor.opacity(0.14) : Color.cyan.opacity(0.14))
                    .frame(width: size, height: size)
                Image(systemName: kind == .application ? "square.grid.2x2.fill" : "folder.fill")
                    .font(.system(size: size * 0.44, weight: .medium))
                    .foregroundStyle(kind == .application ? Color.accentColor : Color.cyan)
            }
        }
    }
}

private struct OptionalAccessibilityID: ViewModifier {
    let id: String?
    func body(content: Content) -> some View {
        if let id {
            content.accessibilityIdentifier(id)
        } else {
            content
        }
    }
}

private struct UsageDetailView: View {
    let row: UsageChange
    let history: [DiskSnapshot]
    let current: DiskSnapshot?
    @Environment(\.dismiss) private var dismiss

    private func computePoints() -> [(Date, Int64)] {
        guard let analysis = current?.analysis else { return [] }
        let now = Date()
        return history.filter {
            $0.source != .manual && $0.date <= now && $0.analysis.map { analysis.isComparable(to: $0) } == true
        }.sorted { $0.date < $1.date }.map { snapshot in
            (snapshot.date, snapshot.analysis?.entrySize(forID: row.id) ?? 0)
        }
    }

    var body: some View {
        let points = computePoints()
        let delta = row.delta

        VStack(alignment: .leading, spacing: 18) {
            // Header
            HStack(spacing: 12) {
                GrowthEntryIconView(entry: row.entry, kind: row.entry.kind, size: 40)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(row.entry.name)
                        .font(.title2.bold())
                    HStack(spacing: 8) {
                        Text("当前 \(growthBytes(row.entry.size))")
                            .font(.callout.weight(.medium))
                            .monospacedDigit()
                        Text("·")
                            .foregroundStyle(.secondary)
                        Text(delta.map(growthDelta) ?? "首次基准")
                            .font(.callout.weight(.semibold))
                            .foregroundStyle((delta ?? 0) > 0 ? Color.orange : ((delta ?? 0) < 0 ? Color.green : Color.secondary))
                            .monospacedDigit()
                    }
                }

                Spacer()

                Button("完成") {
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.cancelAction)
            }

            // Chart Card
            VStack(alignment: .leading, spacing: 8) {
                Text("历史占用趋势")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)

                Chart(Array(points.enumerated()), id: \.offset) { _, point in
                    let gb = Double(point.1) / 1_000_000_000
                    AreaMark(x: .value("日期", point.0), y: .value("GB", gb))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [Color.accentColor.opacity(0.22), Color.accentColor.opacity(0.0)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                    LineMark(x: .value("日期", point.0), y: .value("GB", gb))
                        .foregroundStyle(Color.accentColor)
                        .lineStyle(StrokeStyle(lineWidth: 2))
                    PointMark(x: .value("日期", point.0), y: .value("GB", gb))
                        .foregroundStyle(Color.accentColor)
                }
                .frame(height: 150)
                .chartYAxisLabel("GB")
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day, count: growthDayStride(points.map { $0.0 }))) { _ in
                        AxisGridLine()
                        AxisValueLabel(format: .dateTime.month(.twoDigits).day(.twoDigits))
                    }
                }
            }
            .padding(14)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            )

            // Locations
            Text("关联目录")
                .font(.headline)

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(row.entry.locations, id: \.path) { location in
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 8) {
                                    Text(growthBytes(location.size))
                                        .font(.system(size: 13.5, weight: .bold, design: .rounded))
                                        .monospacedDigit()
                                    Text(location.reason)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(Color.primary.opacity(0.06), in: Capsule())
                                }
                                Text(location.path)
                                    .font(.system(size: 11.5, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .textSelection(.enabled)
                            }
                            Spacer()
                            Button {
                                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: location.path)])
                            } label: {
                                Label("在 Finder 查看", systemImage: "folder")
                                    .font(.caption.weight(.medium))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .disabled(!FileManager.default.fileExists(atPath: location.path))
                        }
                        .padding(12)
                        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 1)
                        )
                    }
                }
            }

            Text("关联目录用于解释占用，不表示监控了应用的文件写入行为。共享或无法确认归属的数据保留在目录分析中。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(24)
        .frame(width: 680, height: 560)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("growthDetail")
    }
}

private struct GrowthDirectoryBrowser: View {
    @ObservedObject var recording: SnapshotScheduler
    @State private var search = ""
    @State private var selected: UsageChange?

    var body: some View {
        let dashboard = recording.preparedDashboard
        let rows = dashboard?.directoryBrowserRows(search: search) ?? []
        let maxSize = dashboard?.maxDirSize ?? 1

        VStack(alignment: .leading, spacing: 16) {
            // Top Header & Search Card
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center) {
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(Color.cyan.opacity(0.14))
                                .frame(width: 36, height: 36)
                            Image(systemName: "folder.fill.badge.gearshape")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(.cyan)
                        }
                        .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("目录占用与变化")
                                .font(.system(size: 17, weight: .bold))
                            Text("历史目录摘要 · 包含子目录占用，不能逐行相加。点击查看趋势与路径。")
                                .font(.system(size: 12.5))
                                .foregroundStyle(.secondary)
                        }
                    }

                    Spacer()

                    Text(rows.count > 300 ? "显示前 300 / 共 \(rows.count) 个目录" : "共 \(rows.count) 个目录")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.primary.opacity(0.06), in: Capsule())
                }

                GrowthSearchBar(placeholder: "按目录名称或完整路径搜索", text: $search)
            }
            .padding(16)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            )

            // Directory List Card
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(Array(rows.prefix(300))) { row in
                        GrowthEntryRowButton(
                            row: row,
                            kind: .directory,
                            maxSize: maxSize
                        ) {
                            selected = row
                        }
                    }
                }
                .padding(10)
            }
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            )
            .accessibilityIdentifier("growthDirectoryList")

            Text(rows.count > 300 ? "显示前 300 个目录；搜索可缩小范围。" : "共 \(rows.count) 个目录；默认保存扫描根目录下五层摘要，深层内容计入父目录总量。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
        }
        .padding(24)
        .sheet(item: $selected) { row in
            UsageDetailView(row: row, history: recording.history, current: recording.latestSnapshot)
        }
    }
}

private struct RecordingSettingsView: View {
    @ObservedObject var recording: SnapshotScheduler
    @ObservedObject var settings: RecordingSettings

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Card 1: Daily Automatic Recording
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.accentColor.opacity(0.14))
                                .frame(width: 32, height: 32)
                            Image(systemName: "clock.badge.checkmark.fill")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(Color.accentColor)
                        }
                        .accessibilityHidden(true)
                        Text("每天自动记录")
                            .font(.system(size: 15, weight: .semibold))
                    }

                    Divider().opacity(0.6)

                    HStack(alignment: .center, spacing: 16) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("每天使用电脑时记录一次")
                                .font(.system(size: 13.5, weight: .medium))
                            Text("在每日首次唤醒或使用电脑时自动保存一份完整容量基准")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Toggle("每天使用电脑时记录一次", isOn: Binding(get: { recording.automaticEnabled }, set: recording.setAutomaticEnabled))
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .accessibilityIdentifier("automaticRecordingToggle")
                    }

                    Divider().opacity(0.6)

                    HStack(alignment: .center, spacing: 16) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("登录时启动 DiskHog")
                                .font(.system(size: 13.5, weight: .medium))
                            Text("登录、唤醒或跨日使用时检查今日记录。关闭分析窗口不影响记录；退出 DiskHog 后停止，下一次登录可重新启动。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Toggle("登录时启动 DiskHog", isOn: Binding(get: { settings.loginEnabled }, set: settings.setLoginEnabled))
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .disabled(AppEnvironment.isUITesting)
                            .accessibilityIdentifier("launchAtLoginToggle")
                    }

                    if settings.needsApproval {
                        HStack {
                            Image(systemName: "exclamationmark.shield.fill")
                                .foregroundStyle(.orange)
                            Text("需要在系统设置中允许后台启动")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button("前往系统设置允许后台启动") {
                                settings.openLoginSettings()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                        .padding(10)
                        .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }

                    if let error = settings.error {
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
                .padding(18)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )

                // Card 2: Scan Scope & Measurement
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.cyan.opacity(0.14))
                                .frame(width: 32, height: 32)
                            Image(systemName: "externaldrive.fill.badge.checkmark")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.cyan)
                        }
                        .accessibilityHidden(true)
                        Text("扫描范围与统计口径")
                            .font(.system(size: 15, weight: .semibold))
                    }

                    Divider().opacity(0.6)

                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("默认扫描目录")
                                .font(.system(size: 13.5, weight: .medium))
                            Text("当前用户目录（包括隐藏项目）、/Applications")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        HStack(spacing: 6) {
                            Label("~/ 个人目录", systemImage: "house.fill")
                                .font(.caption.weight(.medium))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.primary.opacity(0.06), in: Capsule())
                            Label("/Applications", systemImage: "app.badge.fill")
                                .font(.caption.weight(.medium))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.primary.opacity(0.06), in: Capsule())
                        }
                    }

                    Divider().opacity(0.6)

                    HStack(alignment: .center, spacing: 16) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("包括系统共享数据（/Library）")
                                .font(.system(size: 13.5, weight: .medium))
                            Text("系统共享目录可能受独立权限保护。范围更改后点击“扫描现在”；每日基准仍保持不变，新范围从次日自动记录。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Toggle("包括系统共享数据（/Library）", isOn: Binding(
                            get: { recording.includesSharedLibrary },
                            set: recording.setIncludesSharedLibrary
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .disabled(recording.isScanning)
                        .accessibilityIdentifier("sharedLibraryToggle")
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "shield.lefthalf.filled")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .padding(.top, 2)
                            Text("其他用户、系统保护区和外接盘不在此范围内。权限不足或扫描中断时，不会创建有效历史。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "cube.transparent")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .padding(.top, 2)
                            Text("目录按文件已分配空间统计，避免稀疏文件逻辑容量高估。共享块可能重叠，目录元数据未计入。卷级可用容量包含系统可回收空间，不能强行对齐。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .padding(18)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )

                // Card 3: History Retention
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.indigo.opacity(0.14))
                                .frame(width: 32, height: 32)
                            Image(systemName: "archivebox.fill")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.indigo)
                        }
                        .accessibilityHidden(true)
                        Text("历史记录")
                            .font(.system(size: 15, weight: .semibold))
                        Spacer()
                        Text("仅保存在本机 · 保留 90 天")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color.primary.opacity(0.06), in: Capsule())
                    }

                    Divider().opacity(0.6)

                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "calendar.badge.checkmark")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .padding(.top, 2)
                            Text("每日基准不被手动扫描覆盖；只保留最新一次手动扫描。缺失日期留空，与上一份可比记录比较。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "link")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .padding(.top, 2)
                            Text("应用按标识或唯一同名目录关联，详情显示依据；共享和未知归属内容可在目录中查看。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(18)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )
            }
            .padding(24)
        }
        .accessibilityIdentifier("growthSettings")
    }
}

private func growthDayStride(_ dates: [Date]) -> Int {
    guard let first = dates.min(), let last = dates.max() else { return 1 }
    return max(1, (Calendar.current.dateComponents([.day], from: first, to: last).day ?? 1) / 6)
}

private func growthBytes(_ bytes: Int64) -> String {
    if bytes == 0 { return "0 B" }
    return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
}

private func growthDelta(_ bytes: Int64) -> String {
    if bytes == 0 { return "无变化" }
    return (bytes > 0 ? "+" : "−") + growthBytes(bytes == .min ? .max : abs(bytes))
}

/// Deterministic samples use the same production views, storage and comparison code.
enum GrowthSampleData {
    @MainActor static func seed(_ storage: any SnapshotStoring) {
        for day in [-2, -1, 0] {
            let date = Calendar.current.date(byAdding: .day, value: day, to: Date())!
            let size = Int64(5 + day) * 1_000_000_000
            let path = "/Users/demo/Library/Containers/com.example.editor"
            let entries = [
                UsageEntry(id: "application:com.example.editor", name: "示例编辑器", kind: .application,
                           size: size, locations: [.init(path: path, size: size, reason: "应用标识匹配 · Containers")]),
                UsageEntry(id: "directory:" + path, name: "com.example.editor", kind: .directory,
                           size: size, locations: [.init(path: path, size: size, reason: "目录汇总")])
            ]
            let analysis = UsageAnalysis(version: 1, volumeID: "demo", scope: ["/Users/demo", "/Applications", "/Library"],
                                         metric: "logical-bytes-v1-depth5", startedAt: date, entries: entries)
            try? storage.saveSnapshot(DiskSnapshot(date: date, totalSize: 512_000_000_000, availableSize: 180_000_000_000 - size,
                                                   topItems: [], source: .automatic, analysis: analysis))
        }
    }
}
