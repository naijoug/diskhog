import SwiftUI
import AppKit

private let growthChineseLocale = Locale(identifier: "zh_CN")

func growthTimestamp(_ date: Date, includeSeconds: Bool = false) -> String {
    date.formatted(
        Date.FormatStyle(date: .abbreviated, time: includeSeconds ? .standard : .shortened)
            .locale(growthChineseLocale)
    )
}

extension VolumeCapacityMonitor {
    var updateDescription: String {
        guard let latest else { return readFailed ? "容量读取失败" : "读取容量中…" }
        let time = growthTimestamp(latest.measuredAt)
        return readFailed ? "刷新失败 · \(time)" : "更新于 \(time)"
    }
}

extension SpaceCategory {
    var color: Color {
        switch self {
        case .application: return .accentColor
        case .developerTool: return .purple
        case .residue: return .orange
        case .workspace: return .cyan
        }
    }
}

struct GrowthInfoHint: View {
    let text: String
    @State private var isHovered = false

    var body: some View {
        Image(systemName: "info.circle")
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(isHovered ? Color.primary : Color.secondary.opacity(0.75))
            .frame(width: 16, height: 16)
            .contentShape(Rectangle())
            .onHover { isHovered = $0 }
            .help(text)
            .accessibilityLabel(text)
    }
}

struct GrowthSectionHeader: View {
    let icon: String
    let color: Color
    let title: String
    var badge: String? = nil
    var badgeTooltip: String? = nil
    let tooltip: String
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(color.opacity(0.14))
                    .frame(width: 30, height: 30)
                Image(systemName: icon)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(color)
            }
            .accessibilityHidden(true)

            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)

            if let badge {
                Text(badge)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Color.primary.opacity(0.06), in: Capsule())
                    .help(badgeTooltip ?? tooltip)
            }

            Image(systemName: "info.circle")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(isHovered ? Color.primary : Color.secondary.opacity(0.65))
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .help(tooltip)
    }
}

struct ComparisonWindowToolbar: View {
    @Binding var window: ComparisonWindow
    let comparableSnapshots: [DiskSnapshot]
    let baseline: DiskSnapshot?

    private var customLabel: String {
        if case .custom = window, let baseline {
            return baseline.date.formatted(.dateTime.month(.twoDigits).day(.twoDigits))
        }
        return "基准"
    }

    private var customTooltip: String {
        if case .custom = window, let baseline {
            return "当前自选对比基准：\(growthTimestamp(baseline.date))（点击可切换其他历史日期）"
        }
        return "自选任意历史采集日期作为对比基准"
    }

    private var isCustom: Bool {
        if case .custom = window { return true }
        return false
    }

    var body: some View {
        HStack(spacing: 3) {
            GrowthChipButton(
                title: "上次",
                isSelected: window == .previousRecord,
                tooltip: ComparisonWindow.previousRecord.detailDescription
            ) {
                window = .previousRecord
            }
            GrowthChipButton(
                title: "7天",
                isSelected: window == .days7,
                tooltip: ComparisonWindow.days7.detailDescription
            ) {
                window = .days7
            }
            .accessibilityIdentifier("growthBaseline7Days")
            GrowthChipButton(
                title: "30天",
                isSelected: window == .days30,
                tooltip: ComparisonWindow.days30.detailDescription
            ) {
                window = .days30
            }
            if !comparableSnapshots.isEmpty {
                Menu {
                    ForEach(comparableSnapshots.reversed()) { snap in
                        Button {
                            window = .custom(snap.id)
                        } label: {
                            let label = growthTimestamp(snap.date)
                            if baseline?.id == snap.id, case .custom = window {
                                Label(label, systemImage: "checkmark")
                            } else {
                                Text(label)
                            }
                        }
                    }
                    if case .custom = window {
                        Divider()
                        Button("恢复“较上次”") {
                            window = .previousRecord
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "calendar")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(customLabel)
                            .font(.system(size: 12, weight: isCustom ? .semibold : .medium))
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8.5, weight: .semibold))
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .foregroundStyle(isCustom ? Color.white : Color.secondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(isCustom ? Color.accentColor : Color.clear)
                    )
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help(customTooltip)
            }
        }
        .padding(3)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
}

struct GrowthChipButton: View {
    let title: String
    var icon: String? = nil
    let isSelected: Bool
    var tooltip: String? = nil
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 11, weight: .semibold))
                        .accessibilityHidden(true)
                }
                Text(title)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)
            }
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(isSelected ? Color.white : (isHovered ? Color.primary : Color.secondary))
            .padding(.horizontal, 9)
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
        .help(tooltip ?? title)
        .accessibilityLabel(title)
    }
}

struct ChangeFilterBar: View {
    @Binding var filter: ChangeFilter
    let includesStreak: Bool
    let isTree: Bool
    var includesSpike = false

    private var options: [ChangeFilter] {
        var items: [ChangeFilter] = [.all, .increased, .decreased]
        if includesStreak { items.append(.streak) }
        if includesSpike { items.append(.spike) }
        return items
    }

    var body: some View {
        HStack(spacing: 3) {
            ForEach(options) { item in
                ChangeFilterIconButton(
                    item: item,
                    isSelected: filter == item,
                    isTree: isTree
                ) {
                    filter = item
                }
            }
        }
        .padding(3)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
}

private struct ChangeFilterIconButton: View {
    let item: ChangeFilter
    let isSelected: Bool
    let isTree: Bool
    let action: () -> Void
    @State private var isHovered = false

    private var accentColor: Color {
        switch item {
        case .all: return .accentColor
        case .increased, .streak: return .orange
        case .spike: return .purple
        case .decreased: return .green
        }
    }

    private var unselectedTint: Color {
        switch item {
        case .all: return isHovered ? .primary : .secondary
        case .increased, .streak: return isHovered ? .orange : Color.orange.opacity(0.82)
        case .spike: return isHovered ? .purple : Color.purple.opacity(0.82)
        case .decreased: return isHovered ? .green : Color.green.opacity(0.82)
        }
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: item.iconName)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(isSelected ? Color.white : unselectedTint)
                .frame(width: 32, height: 26)
                .background(
                    Group {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(accentColor)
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
        .help(item.tooltip(isTree: isTree))
        .accessibilityLabel(item.accessibilityTitle)
    }
}

struct GrowthIconActionButton: View {
    let icon: String
    let tooltip: String
    var isDisabled: Bool = false
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(isDisabled ? Color.secondary.opacity(0.4) : (isHovered ? Color.primary : Color.secondary))
                .frame(width: 24, height: 22)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(!isDisabled && isHovered ? Color.primary.opacity(0.08) : Color.primary.opacity(0.04))
                )
                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .onHover { isHovered = $0 }
        .help(tooltip)
        .accessibilityLabel(tooltip)
    }
}

struct UsageColumnHeaderButton: View {
    let title: String
    let isActive: Bool
    let isAscending: Bool
    let width: CGFloat
    let tooltip: String
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Text(title)
                    .font(.system(size: 11, weight: isActive ? .semibold : .medium))
                    .lineLimit(1)
                Image(systemName: isActive ? (isAscending ? "arrow.up" : "arrow.down") : "arrow.up.arrow.down")
                    .font(.system(size: 9.5, weight: .semibold))
                    .opacity(isActive ? 1.0 : (isHovered ? 0.75 : 0.35))
            }
            .foregroundStyle(isActive ? Color.accentColor : (isHovered ? Color.primary : Color.secondary))
            .frame(width: width, alignment: .trailing)
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(tooltip)
        .accessibilityLabel(title)
    }
}

struct GrowthSearchBar: View {
    let placeholder: String
    @Binding var text: String
    var tooltip: String? = nil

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
                .help("清除搜索内容")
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
        .help(tooltip ?? placeholder)
    }
}

@MainActor
private enum AppIconCache {
    private static var cache: [String: NSImage?] = [:]

    static func icon(for culprit: SpaceCulprit) -> NSImage? {
        guard culprit.category == .application else { return nil }
        if let cached = cache[culprit.id] {
            return cached
        }
        let fm = FileManager.default
        if let bundlePath = culprit.appBundlePath, !bundlePath.isEmpty, fm.fileExists(atPath: bundlePath) {
            let image = NSWorkspace.shared.icon(forFile: bundlePath)
            cache[culprit.id] = image
            return image
        }
        if let bundleID = culprit.bundleID,
           let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            let image = NSWorkspace.shared.icon(forFile: url.path)
            cache[culprit.id] = image
            return image
        }
        for root in ["/Applications", "/System/Applications"] {
            let candidate = "\(root)/\(culprit.name).app"
            if fm.fileExists(atPath: candidate) {
                let image = NSWorkspace.shared.icon(forFile: candidate)
                cache[culprit.id] = image
                return image
            }
        }
        cache[culprit.id] = nil
        return nil
    }
}

struct CulpritIconView: View {
    let culprit: SpaceCulprit
    let size: CGFloat

    var body: some View {
        if culprit.category == .application, let nsImage = AppIconCache.icon(for: culprit) {
            Image(nsImage: nsImage)
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                    .fill(culprit.category.color.opacity(0.14))
                    .frame(width: size, height: size)
                Image(systemName: culprit.id == "residue:trash" ? "trash.fill" : culprit.category.iconName)
                    .font(.system(size: size * 0.44, weight: .medium))
                    .foregroundStyle(culprit.category.color)
            }
        }
    }
}

struct OptionalAccessibilityID: ViewModifier {
    let id: String?
    func body(content: Content) -> some View {
        if let id {
            content.accessibilityIdentifier(id)
        } else {
            content
        }
    }
}

func growthDayStride(_ dates: [Date]) -> Int {
    guard let first = dates.min(), let last = dates.max() else { return 1 }
    return max(1, (Calendar.current.dateComponents([.day], from: first, to: last).day ?? 1) / 6)
}

func growthBytes(_ bytes: Int64) -> String {
    if bytes == 0 { return "0 B" }
    return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
}

func growthDelta(_ bytes: Int64) -> String {
    if bytes == 0 { return "无变化" }
    return (bytes > 0 ? "+" : "−") + growthBytes(bytes == .min ? .max : abs(bytes))
}
