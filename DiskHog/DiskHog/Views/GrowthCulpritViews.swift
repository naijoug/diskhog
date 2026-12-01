import SwiftUI
import Charts
import AppKit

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
        HStack(spacing: 10) {
            Button(action: action) {
                HStack(spacing: 12) {
                    CulpritIconView(culprit: culprit, size: 34)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(culprit.name)
                                .font(.system(size: 13.5, weight: .semibold))
                                .lineLimit(1)
                            Text(culprit.category.shortTitle)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(culprit.category.color)
                                .lineLimit(1)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(culprit.category.color.opacity(0.12), in: Capsule())
                                .help(culprit.category.detailDescription)
                            if culprit.growthStreak >= 2 {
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
                                .help("最近连续 \(culprit.growthStreak) 次有效记录持续增长（每次 ≥ 5 MB）")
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

                    Spacer(minLength: 10)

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
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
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

    var body: some View {
        let points = report.historyPoints(for: culprit)
        let delta = culprit.delta

        VStack(alignment: .leading, spacing: 18) {
            // Header
            HStack(spacing: 12) {
                CulpritIconView(culprit: culprit, size: 42)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(culprit.name)
                            .font(.title2.bold())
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
                        Text(delta.map(growthDelta) ?? "首次基准")
                            .font(.callout.weight(.semibold))
                            .foregroundStyle((delta ?? 0) > 0 ? Color.orange : ((delta ?? 0) < 0 ? Color.green : Color.secondary))
                            .monospacedDigit()
                        if culprit.growthStreak >= 2 {
                            Text("· 连续 \(culprit.growthStreak) 次增长")
                                .font(.callout.weight(.medium))
                                .foregroundStyle(.orange)
                        }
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
            .padding(14)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            )

            // Locations
            HStack {
                Text("关联目录")
                    .font(.headline)
                Spacer()
                Text("按本周期变化幅度排序")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(culprit.locations) { location in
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
                Text("基于路径与包标识静态归类")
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
}
