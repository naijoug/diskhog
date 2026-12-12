import SwiftUI
import Charts
import AppKit

enum CulpritColumns {
    static let spacing: CGFloat = 8
    static let size: CGFloat = 76
    static let delta: CGFloat = 98
    static let rate: CGFloat = 80
    static let actions: CGFloat = 52
}

private extension CulpritGrowthRate {
    var displayText: String {
        switch self {
        case .new: return "新增"
        case .unavailable: return "—"
        case .ratio(let ratio):
            let style: FloatingPointFormatStyle<Double>.Percent = .percent.precision(.fractionLength(0...1))
            let sign = ratio > 0 ? "+" : (ratio < 0 ? "−" : "")
            let magnitude = abs(ratio)
            return sign + magnitude.formatted(magnitude >= 10_000 ? style.notation(.scientific) : style)
        }
    }
}

struct CulpritRowButton: View {
    let culprit: SpaceCulprit
    let abbreviatedHotspot: String
    let maxSize: Int64
    var accessibilityID: String? = nil
    let onRevealInTree: () -> Void
    let action: () -> Void
    @State private var isHovered = false

    private var ratio: Double {
        guard maxSize > 0 else { return 0 }
        return min(1.0, max(0.0, Double(culprit.currentSize) / Double(maxSize)))
    }

    private var deltaText: String {
        culprit.delta.map(growthDelta) ?? "基准"
    }

    private var deltaForeground: Color {
        guard let delta = culprit.delta else { return .secondary }
        if delta > 0 { return .orange }
        if delta < 0 { return .green }
        return .secondary
    }

    private var deltaBackground: Color {
        guard let delta = culprit.delta else { return Color.primary.opacity(0.06) }
        if delta > 0 { return Color.orange.opacity(0.14) }
        if delta < 0 { return Color.green.opacity(0.14) }
        return Color.primary.opacity(0.06)
    }

    private var subtitlePathText: String {
        if let hotDelta = culprit.primaryHotspotDelta, hotDelta > 0,
           culprit.primaryHotspotPath != culprit.locations.first?.path {
            return "主增长：\(abbreviatedHotspot) (\(growthDelta(hotDelta)))"
        }
        return abbreviatedHotspot
    }

    var body: some View {
        let rateText = culprit.growthRate.displayText
        let isSpike = culprit.recentGrowth?.pattern == .spike
        let streakText = isSpike ? "，近期突增" : culprit.growthStreak >= 2 ? "，连续 \(culprit.growthStreak) 次增长" : ""
        ZStack(alignment: .trailing) {
            Button(action: action) {
                HStack(spacing: CulpritColumns.spacing) {
                    CulpritIconView(culprit: culprit, size: 34)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(culprit.name)
                                .font(.system(size: 13.5, weight: .semibold))
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .layoutPriority(1)
                            Text(culprit.category.shortTitle)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(culprit.category.color)
                                .lineLimit(1)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(culprit.category.color.opacity(0.12), in: Capsule())
                                .help(culprit.category.detailDescription)
                            if isSpike {
                                Label("突增", systemImage: "bolt.fill")
                                    .font(.system(size: 10, weight: .semibold))
                                    .lineLimit(1)
                                    .foregroundStyle(Color.purple)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1.5)
                                    .background(Color.purple.opacity(0.14), in: Capsule())
                                    .help(ChangeFilter.spike.tooltip(isTree: false))
                            } else if culprit.growthStreak >= 2 {
                                HStack(spacing: 2) {
                                    Image(systemName: "flame.fill")
                                        .font(.system(size: 9))
                                    Text("\(culprit.growthStreak)连增")
                                        .font(.system(size: 10, weight: .semibold))
                                        .lineLimit(1)
                                }
                                .foregroundStyle(.orange)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(Color.orange.opacity(0.14), in: Capsule())
                                .help("最近连续 \(culprit.growthStreak) 次有效记录持续增长（每次 ≥ 5 MiB）")
                            }
                            if culprit.locations.count > 1 {
                                Text("\(culprit.locations.count)处")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1.5)
                                    .background(Color.primary.opacity(0.06), in: Capsule())
                                    .help("已合并 \(culprit.locations.count) 处关联目录，点击查看详情")
                            }
                        }

                        Text(subtitlePathText)
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }

                    Spacer(minLength: 0)

                    // Relative size mini bar + Byte count
                    VStack(alignment: .trailing, spacing: 5) {
                        Text(growthBytes(culprit.currentSize))
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .monospacedDigit()

                        GeometryReader { geo in
                            ZStack(alignment: .trailing) {
                                Capsule().fill(Color.primary.opacity(0.08))
                                Capsule()
                                    .fill(culprit.category.color.opacity(0.75))
                                    .frame(width: max(4, geo.size.width * ratio))
                            }
                        }
                        .frame(width: 64, height: 4)
                        .accessibilityHidden(true)
                    }
                    .lineLimit(1)
                    .frame(width: CulpritColumns.size, alignment: .trailing)

                    // Delta Pill Badge
                    Text(deltaText)
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(deltaForeground)
                        .monospacedDigit()
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(deltaBackground, in: Capsule())
                        .lineLimit(1)
                        .frame(width: CulpritColumns.delta, alignment: .trailing)

                    Text(rateText)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(width: CulpritColumns.rate, alignment: .trailing)

                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.tertiary)
                        .frame(width: CulpritColumns.actions, alignment: .trailing)
                        .opacity(isHovered && !culprit.primaryHotspotPath.isEmpty ? 0 : 1)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(culprit.name)，\(culprit.category.title)")
            .accessibilityValue("大小 \(growthBytes(culprit.currentSize))，变化 \(deltaText)，增长率 \(rateText)\(streakText)，\(subtitlePathText)")
            .accessibilityHint("查看 \(culprit.locations.count) 处关联目录的详情")
            .modifier(OptionalAccessibilityID(id: accessibilityID))

            if isHovered && !culprit.primaryHotspotPath.isEmpty {
                HStack(spacing: 4) {
                    Button {
                        onRevealInTree()
                    } label: {
                        Image(systemName: "list.bullet.indent")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 24, height: 24)
                            .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .help("在目录树中定位")

                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: culprit.primaryHotspotPath)])
                    } label: {
                        Image(systemName: "folder")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 24, height: 24)
                            .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(!FileManager.default.fileExists(atPath: culprit.primaryHotspotPath))
                    .help("在 Finder 中查看主增长目录")
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(isHovered ? Color.primary.opacity(0.05) : Color.clear)
        )
        .onHover { isHovered = $0 }
    }
}

struct UsageDetailView: View {
    let culprit: SpaceCulprit
    let report: SpaceInsightsReport
    let onRevealInTree: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var showProjects = true

    private var dailyChangeText: String {
        guard let daily = report.dailyChange(for: culprit) else { return "—" }
        if let bytes = Int64(exactly: daily.rounded()) {
            return (bytes == 0 ? growthBytes(0) : growthDelta(bytes)) + "/日"
        }
        let exabytes = abs(daily) / 1e18
        return (daily > 0 ? "+" : "−") + exabytes.formatted(.number.precision(.fractionLength(0...1))) + " EB/日"
    }

    var body: some View {
        let points = report.historyPoints(for: culprit)
        let delta = culprit.delta
        let showingProjects = showProjects && !culprit.derivedDataProjects.isEmpty

        VStack(alignment: .leading, spacing: 18) {
            // Header
            HStack(spacing: 12) {
                CulpritIconView(culprit: culprit, size: 42)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(culprit.name)
                            .font(.title2.bold())
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Text(culprit.category.title)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(culprit.category.color)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(culprit.category.color.opacity(0.14), in: Capsule())
                    }
                    HStack(spacing: 8) {
                        Text("当前 \(growthBytes(culprit.currentSize))")
                            .font(.callout.weight(.medium))
                            .monospacedDigit()
                        Text("·")
                            .foregroundStyle(.secondary)
                        Text("周期变化 \(delta.map(growthDelta) ?? "—")")
                            .font(.callout.weight(.semibold))
                            .foregroundStyle((delta ?? 0) > 0 ? Color.orange : ((delta ?? 0) < 0 ? Color.green : Color.secondary))
                            .monospacedDigit()
                            .accessibilityIdentifier("growthDetailPeriodChange")
                        if report.window != .pinned || report.dailyChange(for: culprit) != nil {
                            Text("·").foregroundStyle(.secondary)
                            Text("日均变化 \(dailyChangeText)")
                                .font(.callout.weight(.semibold))
                                .monospacedDigit()
                                .accessibilityIdentifier("growthDetailDailyChange")
                        }
                    }
                    HStack(spacing: 8) {
                        if let baseline = report.baseline {
                            Text("\(baseline.date.formatted(date: .abbreviated, time: .shortened)) → \(report.current.date.formatted(date: .abbreviated, time: .shortened))")
                                .foregroundStyle(.secondary)
                                .accessibilityIdentifier("growthDetailComparisonDates")
                        }
                        if culprit.growthStreak >= 2 {
                            Text("连续 \(culprit.growthStreak) 次增长").foregroundStyle(.orange)
                        }
                    }
                    .font(.caption)
                }

                Spacer()

                GrowthWatchButton(target: .owner(culprit.id), name: culprit.name)
                Button("完成") {
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.cancelAction)
            }

            // Chart Card
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text(report.window == .pinned ? "操作前后占用" : "历史占用趋势")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    if report.window != .pinned {
                        RecentGrowthSummary(trend: culprit.recentGrowth)
                    }
                }

                if report.window == .pinned {
                    let maximum = max(points.map(\.1).max() ?? 0, 1)
                    ForEach(Array(points.enumerated()), id: \.offset) { index, point in
                        let isCurrent = index == points.count - 1
                        HStack(spacing: 12) {
                            Text(isCurrent ? "当前" : "起点").fontWeight(.medium)
                            Text(point.0.formatted(date: .numeric, time: .standard))
                                .foregroundStyle(.secondary)
                            GeometryReader { proxy in
                                Capsule().fill(Color.primary.opacity(0.06))
                                Capsule().fill(isCurrent ? culprit.category.color : Color.secondary)
                                    .frame(width: proxy.size.width * Double(point.1) / Double(maximum))
                            }
                            .frame(height: 8)
                            Text(growthBytes(point.1))
                                .frame(width: 90, alignment: .trailing)
                        }
                        .monospacedDigit()
                        .padding(.vertical, 5)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier(isCurrent ? "growthPinAfter" : "growthPinBefore")
                    }
                } else {
                    historyChart(points)
                }
            }
            .padding(14)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            )

            // Locations
            HStack {
                if culprit.derivedDataProjects.isEmpty {
                    Text("关联目录")
                        .font(.headline)
                } else {
                    Picker("查看明细", selection: $showProjects) {
                        Text("DerivedData 项目").tag(true)
                        Text("关联目录").tag(false)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
                Spacer()
                Text(showingProjects ? "仅含 DerivedData，已计入 Xcode 总量" : "按本周期变化幅度排序")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if showingProjects {
                        ForEach(culprit.derivedDataProjects) { project in
                            DerivedDataProjectRow(project: project, onRevealInTree: onRevealInTree)
                        }
                    }
                    ForEach(showingProjects ? [] : culprit.locations) { location in
                        let locDelta = location.delta
                        let revealPath = FileManager.default.fileExists(atPath: location.hotspotPath) ? location.hotspotPath : location.path
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 8) {
                                    Text(growthBytes(location.currentSize))
                                        .font(.system(size: 13.5, weight: .bold, design: .rounded))
                                        .monospacedDigit()
                                    if let locDelta {
                                        Text(growthDelta(locDelta))
                                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                                            .foregroundStyle(locDelta > 0 ? Color.orange : (locDelta < 0 ? Color.green : Color.secondary))
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2)
                                            .background(
                                                (locDelta > 0 ? Color.orange : (locDelta < 0 ? Color.green : Color.primary)).opacity(0.12),
                                                in: Capsule()
                                            )
                                            .monospacedDigit()
                                    }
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
                                if location.hotspotPath != location.path {
                                    HStack(spacing: 4) {
                                        Image(systemName: "arrow.turn.down.right")
                                            .font(.system(size: 10))
                                            .foregroundStyle(.orange)
                                        Text("主要变化子目录：\(report.abbreviatedPath(location.hotspotPath))\(location.hotspotDelta.map { " (" + growthDelta($0) + ")" } ?? "")")
                                            .font(.system(size: 11, design: .monospaced))
                                            .foregroundStyle(.orange)
                                            .textSelection(.enabled)
                                    }
                                }
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 6) {
                                Button {
                                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: revealPath)])
                                } label: {
                                    Label("Finder", systemImage: "folder")
                                        .font(.caption.weight(.medium))
                                        .lineLimit(1)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                .fixedSize()
                                .disabled(!FileManager.default.fileExists(atPath: revealPath))
                                .help("在 Finder 中显示该目录")

                                Button {
                                    onRevealInTree(location.hotspotPath)
                                } label: {
                                    Label("定位", systemImage: "list.bullet.indent")
                                        .font(.caption.weight(.medium))
                                        .lineLimit(1)
                                }
                                .buttonStyle(.borderless)
                                .controlSize(.small)
                                .fixedSize()
                                .help("在目录树中展开并定位该目录")
                            }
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

            HStack(spacing: 6) {
                Image(systemName: "shield.lefthalf.filled")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Text(showingProjects ? "按扫描时记录的工作区路径归类，— 表示缺少可比的项目记录" : "基于路径与包标识静态归类")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                GrowthInfoHint(text: "关联目录基于路径与包标识静态归类，不监控实时文件写入。清理前请先在 Finder 中核对目录内容。")
                Spacer()
            }
        }
        .padding(24)
        .frame(width: 720, height: 590)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("growthDetail")
    }

    private func historyChart(_ points: [(Date, Int64)]) -> some View {
        Chart(Array(points.enumerated()), id: \.offset) { _, point in
            let gb = Double(point.1) / 1_000_000_000
            AreaMark(x: .value("日期", point.0), y: .value("GB", gb))
                .foregroundStyle(
                    LinearGradient(
                        colors: [culprit.category.color.opacity(0.22), culprit.category.color.opacity(0.0)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            LineMark(x: .value("日期", point.0), y: .value("GB", gb))
                .foregroundStyle(culprit.category.color)
                .lineStyle(StrokeStyle(lineWidth: 2))
            PointMark(x: .value("日期", point.0), y: .value("GB", gb))
                .foregroundStyle(culprit.category.color)
        }
        .frame(height: 144)
        .chartYAxisLabel("GB")
        .chartXAxis {
            AxisMarks(values: .stride(by: .day, count: growthDayStride(points.map { $0.0 }))) { _ in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.month(.twoDigits).day(.twoDigits))
            }
        }
    }
}

private struct RecentGrowthSummary: View {
    let trend: RecentGrowth?

    private var tint: Color {
        switch trend?.pattern {
        case .spike: return .purple
        case .growing: return .orange
        case .shrinking: return .green
        default: return .secondary
        }
    }

    var body: some View {
        if let trend {
            Text(trend.pattern.rawValue)
                .font(.caption.weight(.semibold))
                .foregroundStyle(tint)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(tint.opacity(0.12), in: Capsule())
                .accessibilityIdentifier("growthPattern")
            Text("近 \(trend.sampleCount) 次 · 净变 \(growthDelta(trend.netChange))")
                .font(.caption)
                .monospacedDigit()
            GrowthInfoHint(text: "按当前记录和此前连续日期的自动记录判断，最多 7 次。每次增减至少 5 MiB 视为持续增长或缩小，最高与最低相差不足 5 MiB 视为稳定。优先识别突增，其余为波动。\n" + ChangeFilter.spike.tooltip(isTree: false))
            Spacer(minLength: 0)
            if trend.peakChange > 0 {
                let from = trend.peakStart.formatted(.dateTime.month(.twoDigits).day(.twoDigits))
                let to = trend.peakEnd.formatted(.dateTime.month(.twoDigits).day(.twoDigits))
                Text("最大增量 \(from) → \(to)  \(growthDelta(trend.peakChange))")
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .accessibilityIdentifier("growthPeakInterval")
            }
        } else {
            Text("需至少 4 个连续记录日的可比数据才能判断近期变化")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("growthPatternInsufficient")
        }
    }
}

private struct DerivedDataProjectRow: View {
    let project: DerivedDataProject
    let onRevealInTree: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(project.name)
                    .font(.headline)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Text("当前 \(growthBytes(project.currentSize))")
                Text("周期变化 \(project.delta.map(growthDelta) ?? "—")")
                    .foregroundStyle((project.delta ?? 0) > 0 ? Color.orange : ((project.delta ?? 0) < 0 ? Color.green : Color.secondary))
            }
            .monospacedDigit()
            if let workspace = project.workspacePath {
                Text("项目路径：\(workspace)")
                    .textSelection(.enabled)
            }
            ForEach(project.sources) { source in
                HStack {
                    Text(source.path)
                        .font(.system(size: 11.5, design: .monospaced))
                        .textSelection(.enabled)
                    Spacer()
                    if source.isDirectFiles { Text("仅直属文件") }
                    if source.isRemoved { Text("仅基准记录") }
                    Button("定位") { onRevealInTree(source.path) }
                        .buttonStyle(.borderless)
                        .help("在目录树中定位构建数据")
                }
            }
            .foregroundStyle(.secondary)
            .font(.caption)
        }
        .padding(12)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
