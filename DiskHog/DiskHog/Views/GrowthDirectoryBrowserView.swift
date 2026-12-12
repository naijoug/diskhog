import SwiftUI
import AppKit

struct VisibleDirectoryTreeRow: Identifiable {
    var id: String { node.path }
    let node: DirectoryDeltaNode
    let parentSize: Int64?

    var parentShare: Double? {
        guard let parentSize, parentSize > 0 else { return nil }
        return min(1, max(0, Double(node.currentSize) / Double(parentSize)))
    }

    // Search returns a flat list. Recover parents from the full tree in one pass,
    // keeping only the sizes needed for displayed matches.
    static func searchRows(_ matches: ArraySlice<DirectoryDeltaNode>, in roots: [DirectoryDeltaNode]) -> [Self] {
        let paths = Set(matches.map(\.path))
        var sizes: [String: Int64] = [:]
        func visit(_ parent: DirectoryDeltaNode) {
            for child in parent.children {
                if paths.contains(child.path) { sizes[child.path] = parent.currentSize }
                if !child.children.isEmpty { visit(child) }
            }
        }
        for root in roots { visit(root) }
        return matches.map { Self(node: $0, parentSize: sizes[$0.path]) }
    }
}

struct GrowthDirectoryBrowser: View {
    @ObservedObject var recording: SnapshotScheduler
    @ObservedObject var insights: SpaceInsightsCoordinator
    @Binding var focusedTreePath: String?

    @State private var search = ""
    @State private var changeFilter: ChangeFilter = .all
    @State private var columnSort: UsageColumnSort = .sizeDescending
    @State private var expandedPaths: Set<String> = []
    @State private var initializedExpansion = false
    @State private var highlightedPath: String?

    private func flattenVisible(
        nodes: [DirectoryDeltaNode],
        report: SpaceInsightsReport,
        limit: Int = 500
    ) -> ([VisibleDirectoryTreeRow], Bool) {
        var result: [VisibleDirectoryTreeRow] = []
        var truncated = false
        func visit(_ list: [DirectoryDeltaNode], parentSize: Int64?) {
            let sorted = report.sortedTreeNodes(list, sort: columnSort)
            for node in sorted {
                if result.count >= limit {
                    truncated = true
                    return
                }
                result.append(VisibleDirectoryTreeRow(node: node, parentSize: parentSize))
                if expandedPaths.contains(node.path), !node.children.isEmpty {
                    visit(node.children, parentSize: node.currentSize)
                }
            }
        }
        visit(nodes, parentSize: nil)
        return (result, truncated)
    }

    private func defaultRootExpansion(_ report: SpaceInsightsReport) -> Set<String> {
        if report.rootNodes.contains(where: { $0.path == report.homePath }) {
            return [report.homePath]
        }
        if let first = report.rootNodes.first {
            return [first.path]
        }
        return []
    }

    private func applyInitialExpansionIfNeeded(_ report: SpaceInsightsReport) {
        if let target = focusedTreePath {
            search = ""
            changeFilter = .all
            expandedPaths.formUnion(report.ancestors(of: target))
            highlightedPath = target
            focusedTreePath = nil
            initializedExpansion = true
            return
        }
        guard !initializedExpansion else { return }
        initializedExpansion = true
        expandedPaths = defaultRootExpansion(report)
    }

    var body: some View {
        let report = insights.report

        VStack(alignment: .leading, spacing: 14) {
            // Top Header & Controls Card
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 12) {
                    let spanBadge: String? = {
                        guard let report, let baseline = report.baseline else { return nil }
                        if report.window == .pinned { return "操作前后" }
                        let from = baseline.date.formatted(.dateTime.month(.twoDigits).day(.twoDigits))
                        let to = report.current.date.formatted(.dateTime.month(.twoDigits).day(.twoDigits))
                        return "\(from) → \(to)"
                    }()
                    let headerTooltip: String = {
                        if let report, let baseline = report.baseline {
                            return "目录变化树：对比 \(baseline.date.formatted(date: .abbreviated, time: .shortened)) → \(report.current.date.formatted(date: .abbreviated, time: .shortened))，逐层展开定位具体目录增量。"
                        }
                        return "目录变化树：按目录层级展开查看占用分布与归属，支持一键定位增长热点。"
                    }()

                    GrowthSectionHeader(
                        icon: "list.bullet.indent",
                        color: .cyan,
                        title: "目录树",
                        badge: spanBadge,
                        tooltip: headerTooltip
                    )

                    Spacer(minLength: 8)

                    if let report {
                        ComparisonWindowToolbar(
                            window: $insights.window,
                            comparableSnapshots: report.comparableSnapshots,
                            baseline: report.baseline
                        )
                    }
                }

                HStack(spacing: 10) {
                    ChangeFilterBar(
                        filter: $changeFilter,
                        includesStreak: false,
                        isTree: true
                    )

                    Spacer(minLength: 8)

                    GrowthSearchBar(
                        placeholder: "搜索目录或归属…",
                        text: $search,
                        tooltip: "按目录名称、完整路径或归属应用名称搜索"
                    )
                    .frame(minWidth: 160, maxWidth: 280)
                }
            }
            .padding(16)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            )

            // Tree or Search List Card
            if let report {
                let activeRoots = report.filteredTreeRoots(filter: changeFilter)
                let searchMatches = search.isEmpty ? [] : report.searchDirectories(search, filter: changeFilter, sort: columnSort)

                VStack(spacing: 0) {
                    // Slim Finder-style Table Column Header Bar
                    HStack(spacing: 8) {
                        if search.isEmpty {
                            GrowthIconActionButton(
                                icon: "arrow.up.left.and.arrow.down.right",
                                tooltip: "展开变化显著（≥ 50 MB）的目录层级",
                                isDisabled: report.baseline == nil || activeRoots.isEmpty
                            ) {
                                expandedPaths = report.autoExpandedAncestors(in: activeRoots, filter: changeFilter)
                            }
                            GrowthIconActionButton(
                                icon: "arrow.down.right.and.arrow.up.left",
                                tooltip: "全部收起至顶层根目录"
                            ) {
                                highlightedPath = nil
                                expandedPaths = defaultRootExpansion(report)
                            }
                        }

                        Text(search.isEmpty ? "共 \(report.directoryNodeCount) 个目录" : "匹配 \(searchMatches.count) 个目录")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .lineLimit(1)

                        GrowthInfoHint(text: "默认记录 5 层目录树；≥ 20 MB 的大目录自动下探记录至第 8 层热点。切换顶部 +/- 图标可仅保留有对应变化的分支。")

                        Spacer(minLength: 8)

                        Text("占父目录")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(width: 68)
                            .help("以父目录当前占用为基数，不受搜索或筛选影响")

                        UsageColumnHeaderButton(
                            title: "大小",
                            isActive: columnSort.isSizeColumn,
                            isAscending: columnSort.isAscending,
                            width: 76,
                            tooltip: "点击按当前占用大小排序（再次点击切换升降序）"
                        ) {
                            columnSort.toggleSize()
                        }

                        UsageColumnHeaderButton(
                            title: "变化",
                            isActive: columnSort.isDeltaColumn,
                            isAscending: columnSort.isAscending,
                            width: 96,
                            tooltip: "点击按本周期变化量排序（↓ 增加最多优先 / ↑ 减少最多优先）"
                        ) {
                            columnSort.toggleDelta()
                        }

                        Spacer()
                            .frame(width: search.isEmpty ? 52 : 78)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.primary.opacity(0.025))

                    Divider().opacity(0.6)

                    ScrollViewReader { scrollProxy in
                        ScrollView {
                            LazyVStack(spacing: 2) {
                                if search.isEmpty {
                                    if activeRoots.isEmpty {
                                        VStack(spacing: 10) {
                                            Image(systemName: "checkmark.circle")
                                                .font(.system(size: 24))
                                                .foregroundStyle(.secondary)
                                                .accessibilityHidden(true)
                                            Text("当前变化筛选下没有匹配的目录分支。")
                                                .font(.callout)
                                                .foregroundStyle(.secondary)
                                            Button("显示全部目录") {
                                                changeFilter = .all
                                            }
                                            .buttonStyle(.bordered)
                                            .controlSize(.small)
                                        }
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 44)
                                    } else {
                                        let (visibleRows, truncated) = flattenVisible(
                                            nodes: activeRoots,
                                            report: report
                                        )
                                        ForEach(visibleRows) { item in
                                            DirectoryTreeRowView(
                                                node: item.node,
                                                parentShare: item.parentShare,
                                                isExpanded: expandedPaths.contains(item.node.path),
                                                isHighlighted: highlightedPath == item.node.path,
                                                showFullPath: false,
                                                abbreviatedPath: report.abbreviatedPath(item.node.path),
                                                onToggleExpand: {
                                                    if expandedPaths.contains(item.node.path) {
                                                        expandedPaths.remove(item.node.path)
                                                    } else {
                                                        expandedPaths.insert(item.node.path)
                                                    }
                                                },
                                                onLocateInTree: nil
                                            )
                                            .id(item.node.path)
                                        }
                                        if truncated {
                                            Text("当前展开节点超过 500 行，已截断；可收起无关分支或使用搜索精确查找。")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                                .padding(.vertical, 8)
                                        }
                                    }
                                } else if searchMatches.isEmpty {
                                    Text("未找到匹配的目录。")
                                        .font(.callout)
                                        .foregroundStyle(.secondary)
                                        .padding(.vertical, 36)
                                } else {
                                    let rows = VisibleDirectoryTreeRow.searchRows(searchMatches.prefix(300), in: report.rootNodes)
                                    ForEach(rows) { item in
                                        let node = item.node
                                        DirectoryTreeRowView(
                                            node: node,
                                            parentShare: item.parentShare,
                                            isExpanded: false,
                                            isHighlighted: false,
                                            showFullPath: true,
                                            abbreviatedPath: report.abbreviatedPath(node.path),
                                            onToggleExpand: nil,
                                            onLocateInTree: {
                                                let target = node.path
                                                search = ""
                                                changeFilter = .all
                                                expandedPaths.formUnion(report.ancestors(of: target))
                                                highlightedPath = target
                                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                                                    withAnimation { scrollProxy.scrollTo(target, anchor: .center) }
                                                }
                                            }
                                        )
                                    }
                                }
                            }
                            .padding(10)
                        }
                        .onAppear {
                            applyInitialExpansionIfNeeded(report)
                            if let highlightedPath {
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                                    withAnimation { scrollProxy.scrollTo(highlightedPath, anchor: .center) }
                                }
                            }
                        }
                        .onChange(of: focusedTreePath) { newTarget in
                            guard let newTarget else { return }
                            search = ""
                            changeFilter = .all
                            expandedPaths.formUnion(report.ancestors(of: newTarget))
                            highlightedPath = newTarget
                            focusedTreePath = nil
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                                withAnimation { scrollProxy.scrollTo(newTarget, anchor: .center) }
                            }
                        }
                        .onChange(of: changeFilter) { newFilter in
                            columnSort = UsageColumnSort.recommended(for: newFilter, hasBaseline: report.baseline != nil)
                            if newFilter == .increased || newFilter == .decreased {
                                let roots = report.filteredTreeRoots(filter: newFilter)
                                expandedPaths = report.autoExpandedAncestors(in: roots, filter: newFilter)
                            } else if expandedPaths.isEmpty {
                                expandedPaths = defaultRootExpansion(report)
                            }
                        }
                    }
                }
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )
                .accessibilityIdentifier("growthDirectoryList")
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "folder.badge.questionmark")
                        .font(.system(size: 30))
                        .foregroundStyle(.secondary)
                    Text("尚未生成目录快照")
                        .font(.headline)
                    Text("完成一次目录扫描后即可在此逐层展开浏览每个目录的大小与日变化。")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .accessibilityIdentifier("growthDirectoryList")
            }
        }
        .padding(20)
    }
}

private struct DirectoryTreeRowView: View {
    let node: DirectoryDeltaNode
    let parentShare: Double?
    let isExpanded: Bool
    let isHighlighted: Bool
    let showFullPath: Bool
    let abbreviatedPath: String
    let onToggleExpand: (() -> Void)?
    let onLocateInTree: (() -> Void)?
    @State private var isHovered = false

    private var hasChildren: Bool { !node.children.isEmpty }
    private var deltaForeground: Color {
        guard let d = node.totalDelta else { return .secondary }
        if d > 0 { return .orange }
        if d < 0 { return .green }
        return .secondary
    }
    private var deltaBackground: Color {
        guard let d = node.totalDelta else { return Color.primary.opacity(0.06) }
        if d > 0 { return Color.orange.opacity(0.14) }
        if d < 0 { return Color.green.opacity(0.14) }
        return Color.primary.opacity(0.06)
    }
    private var folderColor: Color {
        node.ownerCategory?.color ?? .cyan
    }

    var body: some View {
        HStack(spacing: 8) {
            if !showFullPath {
                Spacer()
                    .frame(width: CGFloat(min(node.depth, 8)) * 18)

                if hasChildren, let onToggleExpand {
                    Button(action: onToggleExpand) {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 18, height: 18)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                } else {
                    Spacer().frame(width: 18)
                }
            }

            Image(systemName: hasChildren && isExpanded ? "folder.fill" : "folder")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(folderColor)
                .frame(width: 18)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(node.name)
                        .font(.system(size: 13, weight: node.depth <= 1 ? .semibold : .medium))
                        .lineLimit(1)
                    if let ownerName = node.ownerName, let cat = node.ownerCategory {
                        Text(ownerName)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(cat.color)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(cat.color.opacity(0.12), in: Capsule())
                            .lineLimit(1)
                    }
                    if hasChildren, let selfDelta = node.selfDelta, abs(selfDelta) >= 10 * 1024 * 1024 {
                        Text("直属 \(growthDelta(selfDelta))")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(selfDelta > 0 ? Color.orange : Color.green)
                            .lineLimit(1)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background((selfDelta > 0 ? Color.orange : Color.green).opacity(0.10), in: Capsule())
                            .help("当前目录自身直属文件或未展开项的变化量（不含下方子目录）")
                    }
                }
                if showFullPath {
                    Text(abbreviatedPath)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            Spacer(minLength: 8)

            VStack(spacing: 3) {
                if let parentShare {
                    let percent = parentShare > 0 && parentShare < 0.001
                        ? "<0.1%" : parentShare.formatted(.percent.precision(.fractionLength(0...1)))
                    Text(percent)
                        .font(.caption)
                        .monospacedDigit()
                        .accessibilityLabel("占父目录")
                        .accessibilityValue(percent)
                        .accessibilityIdentifier("growthDirectoryShare.\(node.path)")
                    Capsule()
                        .fill(Color.primary.opacity(0.10))
                        .frame(width: 56, height: 4)
                        .overlay(alignment: .leading) {
                            Capsule().fill(folderColor).frame(width: 56 * parentShare)
                        }
                        .accessibilityHidden(true)
                }
            }
            .frame(width: 68)

            Text(growthBytes(node.currentSize))
                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .frame(width: 76, alignment: .trailing)

            // Delta Pill
            Text(node.totalDelta.map(growthDelta) ?? "—")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(deltaForeground)
                .monospacedDigit()
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(deltaBackground, in: Capsule())
                .frame(width: 96, alignment: .trailing)

            HStack(spacing: 4) {
                GrowthWatchButton(target: .directory(node.path), name: node.name)
                if let onLocateInTree {
                    Button(action: onLocateInTree) {
                        Image(systemName: "list.bullet.indent")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .frame(width: 22, height: 22)
                            .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .help("在目录树中展开定位")
                }

                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: node.path)])
                } label: {
                    Image(systemName: "folder")
                        .font(.system(size: 11))
                        .foregroundStyle(isHovered ? Color.primary : Color.secondary)
                        .frame(width: 22, height: 22)
                        .background(Color.primary.opacity(isHovered ? 0.08 : 0.0), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(!FileManager.default.fileExists(atPath: node.path))
                .help("在 Finder 查看")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isHighlighted ? Color.accentColor.opacity(0.14) : (isHovered ? Color.primary.opacity(0.05) : Color.clear))
        )
        .contentShape(Rectangle())
        .onTapGesture {
            if hasChildren {
                onToggleExpand?()
            } else {
                onLocateInTree?()
            }
        }
        .onHover { isHovered = $0 }
    }
}
