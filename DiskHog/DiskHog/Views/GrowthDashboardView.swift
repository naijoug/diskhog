import SwiftUI
import Charts
import AppKit

struct GrowthWorkspace: View {
    @ObservedObject var recording: SnapshotScheduler
    @State private var tab = 0

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color(red: 0.08, green: 0.55, blue: 1.0), Color(red: 0.0, green: 0.38, blue: 0.88)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 38, height: 38)
                    Image(systemName: "externaldrive.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text("DiskHog").font(.title2.bold())
                    Text("每天知道空间花在哪里").font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                if recording.isScanning { ProgressView().controlSize(.small) }
                Button(recording.isScanning ? "取消扫描" : "扫描现在") {
                    if recording.isScanning { recording.cancelScan() } else { recording.scanNow() }
                }
                .buttonStyle(.borderedProminent)
                .tint(recording.isScanning ? .secondary : .accentColor)
                .controlSize(.regular)
                .disabled(AppEnvironment.isUITesting)
                .accessibilityIdentifier("growthScanButton")
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("growthHeader")
            Picker("页面", selection: $tab) {
                Text("空间变化").tag(0)
                Text("目录浏览").tag(1)
                Text("设置").tag(2)
            }.pickerStyle(.segmented).labelsHidden().padding(.horizontal, 24).padding(.bottom, 14)
            Divider()
            Group {
                switch tab {
                case 1: GrowthDirectoryBrowser(recording: recording)
                case 2: RecordingSettingsView(recording: recording, settings: recording.settings)
                default: GrowthOverview(recording: recording)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            HStack {
                Image(systemName: recording.automaticEnabled ? "clock.badge.checkmark" : "pause.circle")
                Text((AppEnvironment.isUITesting ? "示例数据 · " : "") + (recording.automaticEnabled ? recording.status : "自动记录已暂停"))
                    .lineLimit(1).help(recording.status)
                Spacer()
                Text("本地历史 · 保留 90 天")
            }.font(.caption).foregroundStyle(.secondary).padding(.horizontal, 20).padding(.vertical, 10)
        }
        .frame(minWidth: 720, idealWidth: 960, minHeight: 560, idealHeight: 760)
        .task { await recording.reloadHistory(); recording.settings.refresh() }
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

    private var comparison: UsageComparison? {
        recording.latestSnapshot.map { UsageComparison.make(current: $0, history: recording.history) }
    }
    private var rows: [UsageChange] {
        guard let comparison else { return [] }
        return comparison.changes.filter {
            $0.entry.kind == kind && (search.isEmpty || $0.entry.name.localizedCaseInsensitiveContains(search) ||
                                      $0.entry.locations.contains { $0.path.localizedCaseInsensitiveContains(search) })
        }.filter {
            comparison.previous == nil || sort == 1 || (sort == 0 ? ($0.delta ?? 0) > 0 : ($0.delta ?? 0) < 0)
        }.sorted {
            let lhs = sort == 1 || comparison.previous == nil ? $0.entry.size : ($0.delta ?? 0)
            let rhs = sort == 1 || comparison.previous == nil ? $1.entry.size : ($1.delta ?? 0)
            return lhs == rhs ? $0.id < $1.id : (sort == 2 ? lhs < rhs : lhs > rhs)
        }
    }
    private var timeline: [DiskSnapshot] {
        let cutoff = Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? .distantPast
        return recording.history.filter {
            $0.source != .manual && $0.date >= cutoff && $0.date <= Date() &&
                ($0.analysis?.volumeID == comparison?.current.analysis?.volumeID || $0.analysis == nil)
        }.sorted { $0.date < $1.date }
    }

    private var trendDomain: ClosedRange<Double> {
        let values = timeline.map { Double($0.totalSize - $0.availableSize) / 1_000_000_000 }
        let minimum = values.min() ?? 0
        let maximum = values.max() ?? 1
        let padding = max(1, (maximum - minimum) * 0.15)
        return max(0, minimum - padding)...(maximum + padding)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let message = recording.errorMessage {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .font(.callout).foregroundStyle(.orange).textSelection(.enabled)
                        .accessibilityIdentifier("growthError")
                }
                if !recording.settings.loginEnabled {
                    Label("要在每天使用电脑时自动记录，请在设置中开启“登录时启动”。", systemImage: "info.circle")
                        .font(.callout).foregroundStyle(.secondary)
                }
                if let comparison {
                    if comparison.current.analysis?.metric.hasPrefix("logical") == true {
                        Label("旧口径：逻辑大小可能高估虚拟磁盘占用，请扫描现在更新。", systemImage: "info.circle")
                            .font(.callout).foregroundStyle(.orange)
                    }
                    overviewCards(comparison)
                    Text("实际空闲 \(growthBytes(comparison.current.availableSize)) · 可用空间包含 macOS 可回收容量，不能与已用空间直接相加。")
                        .font(.caption).foregroundStyle(.secondary)
                    Text("采集于 \(comparison.current.date.formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption).foregroundStyle(.secondary)
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("磁盘使用趋势").font(.headline)
                            Text("每日基准 · 空缺日期未采集数据").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Picker("历史范围", selection: $days) {
                            Text("7 天").tag(7); Text("30 天").tag(30); Text("90 天").tag(90)
                        }.pickerStyle(.segmented).labelsHidden().frame(width: 210)
                    }
                    Chart(timeline) { snapshot in
                        let usedGB = Double(snapshot.totalSize - snapshot.availableSize) / 1_000_000_000
                        AreaMark(x: .value("日期", snapshot.date), y: .value("已用 GB", usedGB))
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [Color.accentColor.opacity(0.22), Color.accentColor.opacity(0.01)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                        LineMark(x: .value("日期", snapshot.date), y: .value("已用 GB", usedGB))
                            .foregroundStyle(Color.accentColor)
                            .lineStyle(StrokeStyle(lineWidth: 2))
                        PointMark(x: .value("日期", snapshot.date), y: .value("已用 GB", usedGB))
                            .foregroundStyle(Color.accentColor)
                    }.frame(height: 150).chartYAxisLabel("GB")
                    .chartYScale(domain: trendDomain)
                    .chartXAxis {
                        AxisMarks(values: .stride(by: .day, count: growthDayStride(timeline.map(\.date)))) { _ in
                            AxisGridLine(); AxisValueLabel(format: .dateTime.month(.twoDigits).day(.twoDigits))
                        }
                    }
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(nsColor: .controlBackgroundColor))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.07), lineWidth: 1)
                    )
                    .accessibilityIdentifier("growthTrendChart")
                    Text(comparison.current.source == .manual ? "当前显示手动结果；每日趋势仍使用自动基准。" : "当前显示每日自动基准。")
                        .font(.caption).foregroundStyle(.secondary)
                    Divider()
                    HStack {
                        Text("空间变化明细").font(.headline)
                        Spacer()
                        Picker("分析对象", selection: $kind) {
                            Text("应用").tag(UsageEntry.Kind.application)
                            Text("目录").tag(UsageEntry.Kind.directory)
                        }.pickerStyle(.segmented).labelsHidden().frame(width: 160).accessibilityIdentifier("growthKindPicker")
                    }
                    if comparison.current.analysis == nil {
                        Text("这份旧记录只有总量。完成新扫描后可开始积累应用与目录分析。")
                            .foregroundStyle(.secondary)
                    } else {
                        if let previous = comparison.previous {
                            Text("相比 \(previous.date.formatted(date: .abbreviated, time: .shortened)) · 本次 \(comparison.current.date.formatted(date: .abbreviated, time: .shortened))")
                                .font(.caption).foregroundStyle(.secondary)
                        } else {
                            Text("基准已建立 · 下一次有效日记录后显示增长。旧数据或不同范围不能直接比较。")
                                .font(.callout).foregroundStyle(.secondary).accessibilityIdentifier("growthBaselineNotice")
                        }
                        HStack {
                            Picker("排序", selection: $sort) {
                                Text("增长最多").tag(0); Text("占用最大").tag(1); Text("释放最多").tag(2)
                            }.pickerStyle(.segmented).labelsHidden()
                            TextField("搜索应用或路径", text: $search).textFieldStyle(.roundedBorder).frame(maxWidth: 240)
                        }
                        if kind == .directory {
                            Text("目录包含子目录占用，各行不能相加。未归属应用的数据也可在这里查找。")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        if rows.isEmpty {
                            Text("没有符合条件的项目。可切换到“占用最大”或“目录”。")
                                .foregroundStyle(.secondary).padding(.vertical)
                        }
                        LazyVStack(spacing: 0) {
                            ForEach(Array(rows.prefix(100))) { row in
                                Button { selected = row } label: {
                                    HStack(spacing: 12) {
                                        ZStack {
                                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                .fill(Color.accentColor.opacity(0.12))
                                                .frame(width: 28, height: 28)
                                            Image(systemName: kind == .application ? "app.fill" : "folder.fill")
                                                .font(.system(size: 13))
                                                .foregroundStyle(Color.accentColor)
                                        }
                                        .accessibilityHidden(true)
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(row.entry.name).fontWeight(.medium)
                                            Text(row.entry.locations.first?.path ?? "").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                        }
                                        Spacer()
                                        Text(growthBytes(row.entry.size))
                                            .font(.callout.monospacedDigit())
                                        Text(row.delta.map(growthDelta) ?? "基准")
                                            .font(.callout.weight(.medium).monospacedDigit())
                                            .foregroundStyle((row.delta ?? 0) > 0 ? Color.orange : Color.secondary)
                                            .frame(width: 110, alignment: .trailing)
                                        Image(systemName: "chevron.right")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(.tertiary)
                                    }.padding(.horizontal, 12).padding(.vertical, 10).contentShape(Rectangle())
                                }.buttonStyle(.plain).accessibilityIdentifier("growthRow.\(row.entry.name)")
                                Divider().padding(.leading, 52)
                            }
                        }
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color(nsColor: .controlBackgroundColor))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 1)
                        )
                        if rows.count > 100 { Text("显示前 100 项；搜索可定位更多目录。").font(.caption).foregroundStyle(.secondary) }
                    }
                    if let analysis = comparison.current.analysis {
                        Text(analysis.metric.hasPrefix("allocated") ? "按文件已分配空间统计；共享块可能重叠，目录元数据未单独计入。" : "旧记录采用逻辑大小，稀疏虚拟磁盘可能明显高估实际占用；请扫描现在更新。")
                            .font(.caption).foregroundStyle(.secondary)
                        Text("扫描范围：\(analysis.scope.joined(separator: "、"))\n目录统计与卷级已用空间口径不同。系统保护区、其他用户和外接盘未纳入本次范围。")
                            .font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "chart.bar.xaxis").font(.system(size: 42)).foregroundStyle(.blue)
                        Text("开始记录空间变化").font(.title2.bold())
                        Text("完成第一次扫描建立基准；下一次有效日记录后，就能看到哪些应用和目录增长了。")
                            .foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }.frame(maxWidth: .infinity).padding(.vertical, 80).accessibilityIdentifier("growthEmptyState")
                }
            }.padding(24)
        }
        .sheet(item: $selected) { row in
            UsageDetailView(row: row, history: recording.history, current: comparison?.current)
        }
    }

    private func overviewCards(_ comparison: UsageComparison) -> some View {
        HStack(spacing: 14) {
            metric("已用（含可回收）", growthBytes(comparison.current.totalSize - comparison.current.availableSize), .primary, icon: "internaldrive.fill")
            metric(comparison.current.availableForImportantUsage == nil ? "实际空闲" : "可用（含可回收）", growthBytes(comparison.current.availableForImportantUsage ?? comparison.current.availableSize), .blue, icon: "externaldrive.badge.checkmark")
            metric("相比上次净变化", comparison.previous.map {
                growthDelta(($0.availableSize - comparison.current.availableSize) + (comparison.current.totalSize - $0.totalSize))
            } ?? "等待下次记录", .orange, icon: "chart.line.uptrend.xyaxis")
        }
    }
    private func metric(_ title: String, _ value: String, _ color: Color, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.caption)
                    .foregroundStyle(color.opacity(0.85))
                    .accessibilityHidden(true)
                Text(title).font(.callout).foregroundStyle(.secondary)
            }
            Text(value).font(.system(size: 22, weight: .bold, design: .rounded)).foregroundStyle(color).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 1)
        )
    }
}

private struct UsageDetailView: View {
    let row: UsageChange
    let history: [DiskSnapshot]
    let current: DiskSnapshot?
    @Environment(\.dismiss) private var dismiss
    private var points: [(Date, Int64)] {
        guard let analysis = current?.analysis else { return [] }
        return history.filter {
            $0.source != .manual && $0.date <= Date() && $0.analysis.map { analysis.isComparable(to: $0) } == true
        }.sorted { $0.date < $1.date }.map { snapshot in
            (snapshot.date, snapshot.analysis?.entries.first { $0.id == row.id }?.size ?? 0)
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text(row.entry.name).font(.title2.bold())
                Spacer()
                Button("完成") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            Text("当前 \(growthBytes(row.entry.size)) · \(row.delta.map(growthDelta) ?? "首次基准")")
            Chart(Array(points.enumerated()), id: \.offset) { _, point in
                LineMark(x: .value("日期", point.0), y: .value("GB", Double(point.1) / 1_000_000_000))
                PointMark(x: .value("日期", point.0), y: .value("GB", Double(point.1) / 1_000_000_000))
            }.frame(height: 170).chartYAxisLabel("GB")
            .chartXAxis {
                AxisMarks(values: .stride(by: .day, count: growthDayStride(points.map { $0.0 }))) { _ in
                    AxisGridLine(); AxisValueLabel(format: .dateTime.month(.twoDigits).day(.twoDigits))
                }
            }
            Text("关联目录").font(.headline)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(row.entry.locations, id: \.path) { location in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(growthBytes(location.size)).bold()
                                Text(location.reason).font(.caption).foregroundStyle(.secondary)
                                Spacer()
                                Button("在 Finder 查看") {
                                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: location.path)])
                                }.disabled(!FileManager.default.fileExists(atPath: location.path))
                            }
                            Text(location.path).font(.caption).textSelection(.enabled)
                        }
                    }
                }
            }
            Text("关联目录用于解释占用，不表示监控了应用的文件写入行为。共享或无法确认归属的数据保留在目录分析中。")
                .font(.caption).foregroundStyle(.secondary)
        }.padding(24).frame(width: 650, height: 530)
            .accessibilityElement(children: .contain).accessibilityIdentifier("growthDetail")
    }
}

private struct GrowthDirectoryBrowser: View {
    @ObservedObject var recording: SnapshotScheduler
    @State private var search = ""
    @State private var selected: UsageChange?
    private var rows: [UsageChange] {
        guard let snapshot = recording.latestSnapshot else { return [] }
        return UsageComparison.make(current: snapshot, history: recording.history).changes.filter {
            $0.entry.kind == .directory && (search.isEmpty || $0.entry.locations.contains { $0.path.localizedCaseInsensitiveContains(search) })
        }.sorted { $0.entry.size > $1.entry.size }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("目录占用与变化").font(.title2.bold())
            Text("历史目录摘要 · 包含子目录占用，不能逐行相加。点击查看趋势与路径。")
                .font(.callout).foregroundStyle(.secondary)
            TextField("按目录名称或完整路径搜索", text: $search).textFieldStyle(.roundedBorder)
            List(Array(rows.prefix(300))) { row in
                Button { selected = row } label: {
                    HStack {
                        Image(systemName: "folder.fill").foregroundStyle(.blue)
                        Text(row.entry.locations.first?.path ?? row.entry.name).lineLimit(1)
                        Spacer()
                        Text(growthBytes(row.entry.size)).monospacedDigit()
                        Text(row.delta.map(growthDelta) ?? "基准").foregroundStyle(.secondary).frame(width: 100, alignment: .trailing)
                    }.padding(.vertical, 5).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }.accessibilityIdentifier("growthDirectoryList")
            Text(rows.count > 300 ? "显示前 300 个目录；搜索可缩小范围。" : "共 \(rows.count) 个目录；默认保存扫描根目录下五层摘要，深层内容计入父目录总量。")
                .font(.caption).foregroundStyle(.secondary)
        }.padding(24)
            .sheet(item: $selected) { row in UsageDetailView(row: row, history: recording.history, current: recording.latestSnapshot) }
    }
}

private struct RecordingSettingsView: View {
    @ObservedObject var recording: SnapshotScheduler
    @ObservedObject var settings: RecordingSettings
    var body: some View {
        Form {
            Section("每天自动记录") {
                Toggle("每天使用电脑时记录一次", isOn: Binding(get: { recording.automaticEnabled }, set: recording.setAutomaticEnabled))
                    .accessibilityIdentifier("automaticRecordingToggle")
                Toggle("登录时启动 DiskHog", isOn: Binding(get: { settings.loginEnabled }, set: settings.setLoginEnabled))
                    .disabled(AppEnvironment.isUITesting).accessibilityIdentifier("launchAtLoginToggle")
                Text("登录、唤醒或跨日使用时检查今日记录。关闭分析窗口不影响记录；退出 DiskHog 后停止，下一次登录可重新启动。")
                    .foregroundStyle(.secondary)
                if settings.needsApproval {
                    Button("前往系统设置允许后台启动") { settings.openLoginSettings() }
                }
                if let error = settings.error { Text(error).foregroundStyle(.orange) }
            }
            Section("扫描范围与统计口径") {
                Text("当前用户目录（包括隐藏项目）、/Applications")
                Toggle("包括系统共享数据（/Library）", isOn: Binding(
                    get: { recording.includesSharedLibrary }, set: recording.setIncludesSharedLibrary))
                    .disabled(recording.isScanning)
                    .accessibilityIdentifier("sharedLibraryToggle")
                Text("系统共享目录可能受独立权限保护。范围更改后点击“扫描现在”；每日基准仍保持不变，新范围从次日自动记录。")
                    .foregroundStyle(.secondary)
                Text("其他用户、系统保护区和外接盘不在此范围内。权限不足或扫描中断时，不会创建有效历史。")
                    .foregroundStyle(.secondary)
                Text("目录按文件已分配空间统计，避免稀疏文件逻辑容量高估。共享块可能重叠，目录元数据未计入。卷级可用容量包含系统可回收空间，不能强行对齐。")
                    .foregroundStyle(.secondary)
            }
            Section("历史记录") {
                Text("仅保存在本机 · 保留 90 天")
                Text("每日基准不被手动扫描覆盖；只保留最新一次手动扫描。缺失日期留空，与上一份可比记录比较。")
                    .foregroundStyle(.secondary)
                Text("应用按标识或唯一同名目录关联，详情显示依据；共享和未知归属内容可在目录中查看。")
                    .foregroundStyle(.secondary)
            }
        }.formStyle(.grouped).accessibilityIdentifier("growthSettings")
    }
}

private func growthDayStride(_ dates: [Date]) -> Int {
    guard let first = dates.min(), let last = dates.max() else { return 1 }
    return max(1, (Calendar.current.dateComponents([.day], from: first, to: last).day ?? 1) / 6)
}

private func growthBytes(_ bytes: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
}
private func growthDelta(_ bytes: Int64) -> String {
    (bytes > 0 ? "+" : bytes < 0 ? "−" : "") + growthBytes(bytes == .min ? .max : abs(bytes))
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
