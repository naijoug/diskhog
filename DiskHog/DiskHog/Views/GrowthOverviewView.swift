import SwiftUI
import Charts
import AppKit
import UniformTypeIdentifiers

struct GrowthOverview: View {
    @ObservedObject var recording: SnapshotScheduler
    @ObservedObject var capacity: VolumeCapacityMonitor
    @ObservedObject var insights: SpaceInsightsCoordinator
    let onRevealInTree: (String) -> Void

    @State private var chartDays = 30
    @State private var selectedCategory: SpaceCategory? = nil
    @State private var changeFilter: ChangeFilter = .increased
    @State private var columnSort: OverviewColumnSort = .usage(.deltaDescending)
    @State private var search = ""
    @State private var selectedCulpritID: SpaceCulprit.ID?

    private var detailSelection: Binding<SpaceCulprit?> {
        Binding(get: {
            guard let selectedCulpritID else { return nil }
            return insights.report?.culprits.first { $0.id == selectedCulpritID }
        }, set: { selectedCulpritID = $0?.id })
    }

    private func computeTimeline(volumeID: String?) -> [DiskSnapshot] {
        let effectiveDays: Int
        switch insights.window {
        case .days30: effectiveDays = max(chartDays, 30)
        default: effectiveDays = chartDays
        }
        let cutoff = Calendar.current.date(byAdding: .day, value: -effectiveDays, to: Date()) ?? .distantPast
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

    private func selectClosestBaseline(to date: Date, in report: SpaceInsightsReport) {
        guard !report.comparableSnapshots.isEmpty else { return }
        if let nearest = report.comparableSnapshots.min(by: {
            abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date))
        }) {
            insights.window = .custom(nearest.id)
        }
    }

    var body: some View {
        let report = insights.report

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Status Banners
                if let message = recording.errorMessage {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                                .accessibilityHidden(true)
                            Text(message)
                                .font(.callout)
                                .foregroundStyle(.orange)
                                .textSelection(.enabled)
                                .accessibilityIdentifier("growthError")
                            Spacer()
                        }
                        if let diagnostics = recording.errorDiagnostics {
                            ScanFailureDetails(diagnostics: diagnostics)
                                .id(diagnostics.taskID)
                        }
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

                if let latest = capacity.latest {
                    overviewCards(latest: latest, report: report)
                }
                HStack {
                    Text(capacity.updateDescription)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    if insights.isComputing {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.mini)
                            Text("正在计算归属与变化…")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                if let report {
                    let timeline = computeTimeline(volumeID: report.current.analysis?.volumeID)
                    let domain = computeTrendDomain(timeline)
                    let filteredRows = report.filteredCulprits(
                        category: selectedCategory,
                        filter: changeFilter,
                        overviewSort: columnSort,
                        search: search
                    )

                    if report.current.analysis?.metric.hasPrefix("logical") == true {
                        HStack(spacing: 10) {
                            Image(systemName: "info.circle.fill")
                                .foregroundStyle(.orange)
                                .accessibilityHidden(true)
                            Text("旧口径：逻辑大小可能高估虚拟磁盘占用，请重新扫描目录。")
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

                    // 2. Disk Usage Trend & Category Composition Card
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(alignment: .center, spacing: 10) {
                            GrowthSectionHeader(
                                icon: "chart.xyaxis.line",
                                color: .accentColor,
                                title: "容量趋势",
                                tooltip: "每日自动基准的磁盘已用趋势（空缺日期未采集）。点击趋势图上任意日期点即可将该日设为对比基准。"
                            )
                            Spacer(minLength: 8)
                            ComparisonWindowToolbar(
                                window: $insights.window,
                                comparableSnapshots: report.comparableSnapshots,
                                baseline: report.baseline
                            )
                            HStack(spacing: 3) {
                                ForEach([7, 30, 90], id: \.self) { range in
                                    GrowthChipButton(
                                        title: "\(range)天",
                                        isSelected: chartDays == range,
                                        tooltip: "趋势图展示最近 \(range) 天历史"
                                    ) {
                                        chartDays = range
                                    }
                                }
                            }
                            .padding(3)
                            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        }

                        Chart(timeline) { snapshot in
                            let usedGB = Double(snapshot.totalSize - snapshot.availableSize) / 1_000_000_000
                            let isBaseline = snapshot.id == report.baseline?.id
                            let isCurrent = snapshot.id == report.current.id
                            AreaMark(x: .value("日期", snapshot.date), yStart: .value("基线", domain.lowerBound), yEnd: .value("已用 GB", usedGB))
                                .foregroundStyle(
                                    LinearGradient(
                                        colors: [Color.accentColor.opacity(0.22), Color.accentColor.opacity(0.0)],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                            LineMark(x: .value("日期", snapshot.date), y: .value("已用 GB", usedGB))
                                .foregroundStyle(Color.accentColor)
                                .lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                            if isBaseline {
                                RuleMark(x: .value("基准日", snapshot.date))
                                    .foregroundStyle(Color.orange.opacity(0.55))
                                    .lineStyle(StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
                            }
                            PointMark(x: .value("日期", snapshot.date), y: .value("已用 GB", usedGB))
                                .foregroundStyle(isBaseline ? Color.orange : (isCurrent ? Color.accentColor : Color.accentColor.opacity(0.85)))
                                .symbolSize(isBaseline || isCurrent ? 64 : 32)
                        }
                        .frame(height: timeline.isEmpty ? 44 : 132)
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
                        .chartOverlay { proxy in
                            GeometryReader { geometry in
                                Rectangle()
                                    .fill(.clear)
                                    .contentShape(Rectangle())
                                    .onTapGesture { location in
                                        let origin = geometry[proxy.plotAreaFrame].origin
                                        let xPos = location.x - origin.x
                                        if let tappedDate: Date = proxy.value(atX: xPos) {
                                            selectClosestBaseline(to: tappedDate, in: report)
                                        }
                                    }
                            }
                        }
                        .opacity(timeline.isEmpty ? 0 : 1)
                        .overlay {
                            if timeline.isEmpty {
                                Text("此时段内没有每日自动记录。手动扫描可用于操作前后对比。")
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .accessibilityIdentifier("growthTrendChart")

                        CapacityForecastView(history: recording.history, current: report.current)

                        // 4-Category Composition Bar
                        categoryCompositionBar(report)

                        HStack(spacing: 6) {
                            Image(systemName: report.current.source == .manual ? "hand.tap" : "checkmark.seal.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(Color.accentColor)
                                .accessibilityHidden(true)
                            Text(report.current.source == .manual ? "手动预览" : "自动基准")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .help(report.current.source == .manual ? "当前显示最新一次手动扫描；每日趋势仍以自动基准为准。" : "当前显示每日自动采集的基准快照。")
                            Spacer()
                            Text("采集于 \(report.current.date.formatted(date: .abbreviated, time: .shortened))")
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

                    // 3. Space Culprit Ranking Card
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .center, spacing: 10) {
                            let spanBadge: String? = {
                                guard let baseline = report.baseline else { return nil }
                                if report.window == .pinned { return "操作前后" }
                                let spanDays = max(1, Calendar.current.dateComponents([.day], from: baseline.date, to: report.current.date).day ?? 1)
                                return "\(baseline.date.formatted(.dateTime.month(.twoDigits).day(.twoDigits))) → \(report.current.date.formatted(.dateTime.month(.twoDigits).day(.twoDigits))) · \(spanDays)天"
                            }()
                            let rankTooltip: String = {
                                if let baseline = report.baseline {
                                    return "对比 \(baseline.date.formatted(date: .abbreviated, time: .shortened)) → \(report.current.date.formatted(date: .abbreviated, time: .shortened))。已自动合并应用多处关联目录并折叠单链父目录，各条目互斥无重复叠加。"
                                }
                                return "已自动合并应用多处关联目录并折叠单链父目录，各条目互斥无重复叠加。"
                            }()

                            GrowthSectionHeader(
                                icon: "scope",
                                color: .accentColor,
                                title: "空间排行",
                                badge: spanBadge,
                                tooltip: rankTooltip
                            )
                            Spacer(minLength: 8)

                            // Category filter bar
                            HStack(spacing: 3) {
                                GrowthChipButton(
                                    title: "全部",
                                    isSelected: selectedCategory == nil,
                                    tooltip: "显示全部 4 类归属项目"
                                ) {
                                    selectedCategory = nil
                                }
                                ForEach(SpaceCategory.allCases) { category in
                                    GrowthChipButton(
                                        title: category.shortTitle,
                                        icon: category.iconName,
                                        isSelected: selectedCategory == category,
                                        tooltip: category.detailDescription
                                    ) {
                                        selectedCategory = category
                                    }
                                }
                            }
                            .padding(3)
                            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .accessibilityElement(children: .contain)
                            .accessibilityIdentifier("growthKindPicker")
                        }

                        if report.current.analysis == nil {
                            Text("这份旧记录只有总量。完成新扫描后可开始积累应用与目录分析。")
                                .foregroundStyle(.secondary)
                                .padding(.vertical, 12)
                        } else {
                            if report.baseline == nil && report.window != .pinned {
                                HStack(spacing: 8) {
                                    Image(systemName: "flag.checkered")
                                        .foregroundStyle(Color.accentColor)
                                        .accessibilityHidden(true)
                                    Text("基准已建立。可固定起点后再次扫描，或等待下一次自动记录。")
                                        .font(.callout)
                                        .foregroundStyle(.secondary)
                                    GrowthInfoHint(text: "旧数据或不同扫描范围的快照无法直接做差值比较，系统会在下次有效采集后自动开始计算增长。")
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .accessibilityIdentifier("growthBaselineNotice")
                            }

                            // Pure-Icon Change Filter & Search Toolbar
                            HStack(spacing: 10) {
                                ChangeFilterBar(
                                    filter: $changeFilter,
                                    includesStreak: true,
                                    isTree: false,
                                    includesSpike: report.window != .pinned
                                )

                                Spacer(minLength: 8)

                                GrowthSearchBar(
                                    placeholder: "搜索应用或路径…",
                                    text: $search,
                                    tooltip: "按应用名、工具名或关联目录路径过滤"
                                )
                                .frame(minWidth: 160, maxWidth: 260)

                                GrowthExportButton {
                                    GrowthCSV.data(report: report, rows: filteredRows)
                                }
                                .disabled(filteredRows.isEmpty || insights.isComputing ||
                                          (report.window == .pinned && report.baseline == nil))
                            }
                            .onChange(of: changeFilter) { newFilter in
                                columnSort = .usage(.recommended(for: newFilter, hasBaseline: report.baseline != nil))
                            }

                            Divider().opacity(0.6)

                            rankingHeader(count: filteredRows.count, hasBaseline: report.baseline != nil)

                            if filteredRows.isEmpty {
                                VStack(spacing: 10) {
                                    Image(systemName: changeFilter == .increased ? "checkmark.circle" : "magnifyingglass")
                                        .font(.system(size: 26))
                                        .foregroundStyle(.secondary)
                                        .accessibilityHidden(true)
                                    Text(changeFilter == .spike
                                         ? "未找到近期突增的项目。需要至少 4 个连续记录日，且满足突增条件。"
                                         : "当前筛选条件下没有匹配项目。可切换查看全部或调整对比基准。")
                                        .font(.callout)
                                        .foregroundStyle(.secondary)
                                    if changeFilter != .all {
                                        Button("显示全部项目") {
                                            changeFilter = .all
                                            columnSort = .usage(.sizeDescending)
                                        }
                                        .buttonStyle(.bordered)
                                        .controlSize(.small)
                                    }
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 28)
                            } else {
                                LazyVStack(spacing: 2) {
                                    ForEach(Array(filteredRows.prefix(120))) { culprit in
                                        CulpritRowButton(
                                            culprit: culprit,
                                            abbreviatedHotspot: report.abbreviatedPath(culprit.primaryHotspotPath),
                                            maxSize: report.maxCulpritSize,
                                            accessibilityID: "growthRow.\(culprit.name)",
                                            onRevealInTree: {
                                                onRevealInTree(culprit.primaryHotspotPath)
                                            },
                                            action: {
                                                selectedCulpritID = culprit.id
                                            }
                                        )
                                    }
                                }

                                if filteredRows.count > 120 {
                                    Text("显示前 120 项（共 \(filteredRows.count) 项）；搜索或按分类筛选可精确定位。")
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
                    if let analysis = report.current.analysis {
                        let scopeDetail = """
                        \(analysis.metric.hasPrefix("allocated") ? "按文件实际已分配空间统计（避免稀疏虚拟磁盘虚高），各条目目录互斥不重叠。" : "旧记录采用逻辑大小，稀疏虚拟磁盘可能明显高估实际占用；请重新扫描。")
                        扫描范围：\(analysis.scope.joined(separator: "、"))
                        系统保护区、APFS 本地快照、其他用户和外接盘的容量变化已在顶部「目录净变」卡片单独对账。
                        """
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.shield")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .accessibilityHidden(true)
                            Text(analysis.metric.hasPrefix("allocated") ? "已分配空间 · 覆盖 \(analysis.scope.count) 处根目录" : "旧版逻辑大小口径 · 建议重新扫描")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            GrowthInfoHint(text: scopeDetail)
                            Spacer()
                        }
                        .padding(.horizontal, 4)
                    }
                } else if insights.comparisonError == nil && !insights.isComputing {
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
                        Text("首次扫描后可固定起点，再次扫描即可查看前后变化。也可以等待下一次每日自动记录。")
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
        .sheet(item: detailSelection) { culprit in
            if let report {
                UsageDetailView(
                    culprit: culprit,
                    report: report,
                    onRevealInTree: { path in
                        selectedCulpritID = nil
                        onRevealInTree(path)
                    }
                )
            }
        }
        .onChange(of: report?.window) { window in
            if window == .pinned && changeFilter == .spike { changeFilter = .all }
        }
        .onChange(of: report.map { $0.baseline != nil }) { hasBaseline in
            if hasBaseline == false { columnSort = .usage(.sizeDescending) }
            if hasBaseline == true && report?.window == .pinned {
                columnSort = .usage(.recommended(for: changeFilter, hasBaseline: true))
            }
        }
    }

    private func rankingHeader(count: Int, hasBaseline: Bool) -> some View {
        let active = columnSort.resolved(hasBaseline: hasBaseline)
        func header(_ title: String, _ id: String, width: CGFloat, descending: OverviewColumnSort,
                    ascending: OverviewColumnSort, tooltip: String) -> some View {
            let isActive = active == ascending || active == descending
            return UsageColumnHeaderButton(title: title, isActive: isActive, isAscending: active == ascending,
                                           width: width, tooltip: tooltip) {
                columnSort = active == descending ? ascending : descending
            }
            .accessibilityValue(isActive ? (active == ascending ? "升序" : "降序") : "未排序")
            .accessibilityIdentifier(id)
        }
        return HStack(spacing: CulpritColumns.spacing) {
            Text("共 \(count) 项")
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            Spacer(minLength: 0)
            header("大小", "growthSortSize", width: CulpritColumns.size, descending: .usage(.sizeDescending),
                   ascending: .usage(.sizeAscending), tooltip: "按当前占用大小排序")
            header("变化", "growthSortDelta", width: CulpritColumns.delta, descending: .usage(.deltaDescending),
                   ascending: .usage(.deltaAscending), tooltip: "按本周期变化量排序")
                .disabled(!hasBaseline)
            header("增长率", "growthSortRate", width: CulpritColumns.rate, descending: .growthRateDescending,
                   ascending: .growthRateAscending, tooltip: "按相对基准的增长百分比排序")
                .disabled(!hasBaseline)
            Color.clear.frame(width: CulpritColumns.actions, height: 1)
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 2)
    }

    private func overviewCards(latest: VolumeCapacity, report: SpaceInsightsReport?) -> some View {
        let usedRatio = latest.usedRatio
        return HStack(spacing: 14) {
            // Card 1: Live Volume Used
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
                    Text("已用")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    GrowthInfoHint(text: "当前卷已用空间（含 macOS 可回收空间），总容量 \(growthBytes(latest.total))。")
                }

                Text(growthBytes(latest.used))
                    .font(.system(size: 24, weight: .bold, design: .rounded))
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

                Text("已用 \(Int(round(usedRatio * 100)))% · 共 \(growthBytes(latest.total))")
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

            // Card 2: Live Volume Available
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
                    Text(latest.important == nil ? "空闲" : "可用")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    GrowthInfoHint(text: latest.important == nil ? "当前卷实际物理空闲容量（系统未提供可回收容量估算）。" : "macOS 当前可调配容量（含可回收缓存）；实际物理空闲为 \(growthBytes(latest.free))。")
                }

                Text(growthBytes(latest.important ?? latest.free))
                    .accessibilityIdentifier("analysisCapacity")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.accentColor)
                    .monospacedDigit()

                Spacer(minLength: 0)

                Text(latest.important == nil ? "物理空闲" : "实际空闲 \(growthBytes(latest.free))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(16)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            )

            // Card 3: Scanned Directory vs System Delta Reconciliation
            if let report {
                let dirDelta = report.scannedNetDelta
                let deltaColor: Color = {
                    guard let dirDelta else { return .secondary }
                    if dirDelta > 0 { return .orange }
                    if dirDelta < 0 { return .green }
                    return .secondary
                }()
                let deltaIcon: String = {
                    guard let dirDelta else { return "clock.arrow.circlepath" }
                    if dirDelta > 0 { return "arrow.up.right.circle.fill" }
                    if dirDelta < 0 { return "arrow.down.right.circle.fill" }
                    return "equal.circle.fill"
                }()

                VStack(alignment: .leading, spacing: 8) {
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
                        Text("目录净变")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        GrowthInfoHint(text: {
                            var detail = "已扫描目录相对所选基准的净变化（扫描目录总计 \(growthBytes(report.scannedCurrentTotal))）。"
                            if let unscanned = report.unscannedSystemDelta {
                                detail += "\n系统/APFS 快照等未扫描层变化：\(growthDelta(unscanned))（等于卷级已用变化减去已扫描目录变化）。"
                            }
                            return detail
                        }())
                    }

                    Text(dirDelta.map(growthDelta) ?? (report.window == .pinned ? "—" : "首次基准"))
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundStyle(deltaColor)
                        .monospacedDigit()

                    Spacer(minLength: 0)

                    HStack(spacing: 4) {
                        Text("已扫 \(growthBytes(report.scannedCurrentTotal))")
                        if let unscanned = report.unscannedSystemDelta {
                            Text("· 系统层 \(growthDelta(unscanned))")
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(16)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func categoryCompositionBar(_ report: SpaceInsightsReport) -> some View {
        let total = max(Int64(1), SpaceCategory.allCases.reduce(0) { $0 + (report.categoryTotals[$1]?.size ?? 0) })
        return VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach(SpaceCategory.allCases) { cat in
                        let sz = report.categoryTotals[cat]?.size ?? 0
                        if sz > 0 {
                            let width = max(4, geo.size.width * CGFloat(Double(sz) / Double(total)))
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(cat.color.opacity(selectedCategory == nil || selectedCategory == cat ? 0.85 : 0.25))
                                .frame(width: width)
                        }
                    }
                }
            }
            .frame(height: 8)
            .accessibilityHidden(true)

            HStack(spacing: 8) {
                ForEach(SpaceCategory.allCases) { cat in
                    let summary = report.categoryTotals[cat]
                    let size = summary?.size ?? 0
                    let delta = summary?.delta
                    Button {
                        selectedCategory = selectedCategory == cat ? nil : cat
                    } label: {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(cat.color)
                                .frame(width: 7, height: 7)
                            Text(cat.shortTitle)
                                .font(.caption.weight(selectedCategory == cat ? .semibold : .regular))
                                .lineLimit(1)
                            Text(growthBytes(size))
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                                .lineLimit(1)
                            if let delta, delta != 0 {
                                Text(growthDelta(delta))
                                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                    .foregroundStyle(delta > 0 ? Color.orange : Color.green)
                                    .monospacedDigit()
                                    .lineLimit(1)
                            }
                        }
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(selectedCategory == cat ? cat.color.opacity(0.14) : Color.primary.opacity(0.04))
                        )
                    }
                    .buttonStyle(.plain)
                    .help(cat.detailDescription)
                }
                Spacer(minLength: 0)
            }
        }
    }
}

private struct GrowthExportButton: View {
    let makeCSV: () -> Data
    @State private var document: CSVDocument?
    @State private var isExporting = false
    @State private var errorMessage: String?

    var body: some View {
        Button {
            // Freeze the comparison before showing the save panel.
            document = CSVDocument(data: makeCSV())
            isExporting = true
        } label: {
            Label("导出 CSV", systemImage: "square.and.arrow.up")
        }
        .controlSize(.small)
        .help("按当前排序导出全部匹配项，包含采集时间、扫描范围和计量口径")
        .accessibilityIdentifier("growthExportCSV")
        .fileExporter(isPresented: $isExporting, document: document, contentType: .commaSeparatedText,
                      defaultFilename: "DiskHog-空间排行") { result in
            if case .failure(let error) = result {
                errorMessage = error.localizedDescription
            }
        }
        .alert("无法导出 CSV", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("好", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private struct CSVDocument: FileDocument {
        static var readableContentTypes: [UTType] { [.commaSeparatedText] }
        let data: Data

        init(data: Data) {
            self.data = data
        }

        init(configuration: ReadConfiguration) throws {
            guard let contents = configuration.file.regularFileContents else {
                throw CocoaError(.fileReadCorruptFile)
            }
            data = contents
        }

        func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
            FileWrapper(regularFileWithContents: data)
        }
    }
}

private struct ScanFailureDetails: View {
    let diagnostics: ScanDiagnostics
    @State private var expanded = false

    var body: some View {
        ScanDisclosure(title: "查看本次扫描明细", expanded: $expanded) {
            VStack(alignment: .leading, spacing: 8) {
                let source = diagnostics.source == .manual ? "手动扫描" : "自动记录"
                Text("\(source) · \(diagnostics.startedAt.formatted(date: .abbreviated, time: .standard)) · \(diagnostics.phase.rawValue)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ForEach(diagnostics.roots.indices, id: \.self) { index in
                    ScanRootDetail(root: diagnostics.roots[index])
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
        }
        .font(.callout)
    }
}

private struct ScanRootDetail: View {
    let root: ScanRootDiagnostic
    @State private var expanded = false

    var body: some View {
        switch root.status {
        case let .partial(paths):
            ScanDisclosure(title: "\(root.path) · 部分读取（\(paths.count) 项）", expanded: $expanded) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        ForEach(paths.indices, id: \.self) { index in
                            Text(verbatim: paths[index])
                                .textSelection(.enabled)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 160)
            }
        case let .failed(message):
            ScanDisclosure(title: "\(root.path) · 读取失败", expanded: $expanded) {
                Text(verbatim: message).textSelection(.enabled)
            }
        case .pending: rootLabel("未开始")
        case .scanning: rootLabel("扫描中")
        case .completed: rootLabel("已完成")
        case .cancelled: rootLabel("已取消")
        }
    }

    private func rootLabel(_ state: String) -> some View {
        Text("\(root.path) · \(state)").textSelection(.enabled)
    }
}

private struct ScanDisclosure<Content: View>: View {
    let title: String
    @Binding var expanded: Bool
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                expanded.toggle()
            } label: {
                Label(title, systemImage: expanded ? "chevron.down" : "chevron.right")
            }
            .buttonStyle(.plain)
            .accessibilityValue(expanded ? "已展开" : "已折叠")
            if expanded { content().padding(.leading, 16) }
        }
    }
}
