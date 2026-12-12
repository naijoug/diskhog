import Foundation

enum SpaceCategory: String, CaseIterable, Identifiable, Sendable {
    case application
    case developerTool
    case residue
    case workspace

    var id: String { rawValue }

    var title: String {
        switch self {
        case .application: return "应用数据"
        case .developerTool: return "开发与工具缓存"
        case .residue: return "疑似残留与废纸篓"
        case .workspace: return "个人与项目目录"
        }
    }

    var shortTitle: String {
        switch self {
        case .application: return "应用"
        case .developerTool: return "开发"
        case .residue: return "残留"
        case .workspace: return "个人"
        }
    }

    var detailDescription: String {
        switch self {
        case .application: return "应用数据：应用程序包及 Containers、Application Support、Caches 等关联目录"
        case .developerTool: return "开发与工具缓存：Xcode、模拟器、Node/Go/Python/Rust 包缓存与本地模型"
        case .residue: return "疑似残留与废纸篓：废纸篓及未检测到对应已安装应用的遗留目录"
        case .workspace: return "个人与项目目录：桌面、文稿、下载及代码仓库目录"
        }
    }

    var iconName: String {
        switch self {
        case .application: return "square.grid.2x2.fill"
        case .developerTool: return "hammer.fill"
        case .residue: return "archivebox.fill"
        case .workspace: return "folder.fill"
        }
    }
}

enum ComparisonWindow: Equatable, Hashable, Sendable {
    case previousRecord
    case days7
    case days30
    case custom(UUID)
    case pinned

    var title: String {
        switch self {
        case .previousRecord: return "上次"
        case .days7: return "7天"
        case .days30: return "30天"
        case .custom: return "基准"
        case .pinned: return "固定起点"
        }
    }

    var detailDescription: String {
        switch self {
        case .previousRecord: return "对比上一次有效自动记录"
        case .days7: return "对比近 7 天最早的有效自动记录"
        case .days30: return "对比近 30 天最早的有效自动记录"
        case .custom: return "自选任意历史日期作为对比基准"
        case .pinned: return "将最新扫描和本窗口固定的记录对比，包括同一天的两次扫描"
        }
    }

    var storageKey: String? {
        switch self {
        case .previousRecord: return "previousRecord"
        case .days7: return "days7"
        case .days30: return "days30"
        case .custom, .pinned: return nil
        }
    }

    init(storageKey: String?) {
        switch storageKey {
        case "days7": self = .days7
        case "days30": self = .days30
        default: self = .previousRecord
        }
    }

    static func comparableHistory(for current: DiskSnapshot, in history: [DiskSnapshot]) -> [DiskSnapshot] {
        guard let analysis = current.analysis else { return [] }
        return history.filter {
            $0.id != current.id &&
                $0.date < current.date &&
                $0.source != .manual &&
                !Calendar.current.isDate($0.date, inSameDayAs: current.date) &&
                $0.analysis.map { analysis.isComparable(to: $0) } == true
        }.sorted { $0.date < $1.date }
    }

    static func resolveBaseline(
        for current: DiskSnapshot,
        window: ComparisonWindow,
        history: [DiskSnapshot],
        pinned: DiskSnapshot? = nil
    ) -> DiskSnapshot? {
        let candidates = comparableHistory(for: current, in: history)
        switch window {
        case .previousRecord:
            return candidates.last
        case .days7:
            let cutoff = Calendar.current.date(byAdding: .day, value: -7, to: current.date) ?? .distantPast
            return candidates.first(where: { $0.date >= cutoff }) ?? candidates.last
        case .days30:
            let cutoff = Calendar.current.date(byAdding: .day, value: -30, to: current.date) ?? .distantPast
            return candidates.first(where: { $0.date >= cutoff }) ?? candidates.last
        case .custom(let id):
            return candidates.first(where: { $0.id == id }) ?? candidates.last
        case .pinned:
            // A missing or incompatible pin must never fall back to a different day.
            guard let pinned, !pinned.isSummaryOnly, pinned.id != current.id,
                  pinned.date < current.date, let before = pinned.analysis,
                  current.analysis?.isComparable(to: before) == true else { return nil }
            return pinned
        }
    }
}

enum ChangeFilter: String, CaseIterable, Identifiable, Sendable {
    case all
    case increased
    case decreased
    case streak
    case spike

    var id: String { rawValue }

    var iconName: String {
        switch self {
        case .all: return "list.bullet"
        case .increased: return "arrow.up.right"
        case .decreased: return "arrow.down.right"
        case .streak: return "flame.fill"
        case .spike: return "bolt.fill"
        }
    }

    var accessibilityTitle: String {
        switch self {
        case .all: return "全部"
        case .increased: return "空间增加"
        case .decreased: return "空间减少"
        case .streak: return "连续增加"
        case .spike: return "近期突增"
        }
    }

    func tooltip(isTree: Bool) -> String {
        switch self {
        case .all:
            return "显示全部项目（不按增减过滤）"
        case .increased:
            return isTree
                ? "仅看空间增加 (+) 的目录分支，并自动展开定位"
                : "仅看相比基准体积增加 (+) 的项目"
        case .decreased:
            return isTree
                ? "仅看空间减少 (−) 的目录分支，并自动展开定位"
                : "仅看相比基准体积减少 (−) 的项目"
        case .streak:
            return "仅看连续 ≥ 2 次有效记录持续增加的项目"
        case .spike:
            return "最近 4 至 7 个连续记录日中，净增至少 50 MiB，且一次增量占全部增量的 70% 以上。与所选基准无关。"
        }
    }
}

enum UsageColumnSort: Equatable, Sendable {
    case sizeDescending
    case sizeAscending
    case deltaDescending
    case deltaAscending

    var isSizeColumn: Bool {
        self == .sizeDescending || self == .sizeAscending
    }

    var isDeltaColumn: Bool {
        self == .deltaDescending || self == .deltaAscending
    }

    var isAscending: Bool {
        self == .sizeAscending || self == .deltaAscending
    }

    mutating func toggleSize() {
        self = (self == .sizeDescending) ? .sizeAscending : .sizeDescending
    }

    mutating func toggleDelta() {
        self = (self == .deltaDescending) ? .deltaAscending : .deltaDescending
    }

    static func recommended(for filter: ChangeFilter, hasBaseline: Bool) -> UsageColumnSort {
        guard hasBaseline else { return .sizeDescending }
        switch filter {
        case .all: return .sizeDescending
        case .increased, .streak, .spike: return .deltaDescending
        case .decreased: return .deltaAscending
        }
    }
}

enum OverviewColumnSort: Equatable, Sendable {
    case usage(UsageColumnSort)
    case growthRateDescending
    case growthRateAscending

    func resolved(hasBaseline: Bool) -> Self {
        if hasBaseline { return self }
        if case .usage(let sort) = self, sort.isSizeColumn { return self }
        return .usage(.sizeDescending)
    }
}

enum CulpritGrowthRate: Equatable, Sendable {
    case ratio(Double)
    case new
    case unavailable
}

struct SpaceCulpritLocation: Equatable, Identifiable, Sendable {
    var id: String { path }
    let path: String
    let currentSize: Int64
    let previousSize: Int64?
    var delta: Int64? { previousSize.map { currentSize - $0 } }
    let reason: String
    let hotspotPath: String
    let hotspotDelta: Int64?
}

struct DerivedDataProject: Identifiable, Equatable, Sendable {
    struct Source: Identifiable, Equatable, Sendable {
        var id: String { path }
        let path: String
        let isDirectFiles: Bool
        let isRemoved: Bool
    }

    let workspacePath: String?
    var id: String { workspacePath ?? "unknown" }
    var name: String {
        guard let workspacePath else { return "未识别项目" }
        let file = (workspacePath as NSString).lastPathComponent
        if file.hasSuffix(".xcodeproj") || file.hasSuffix(".xcworkspace") {
            return (file as NSString).deletingPathExtension
        }
        return file
    }
    let currentSize: Int64
    let previousSize: Int64?
    var delta: Int64? { previousSize.map { currentSize - $0 } }
    let sources: [Source]
}

/// A recent pattern describes the measured series, independently of the two
/// records selected for the period delta. Missing measurements break the run.
struct RecentGrowth: Equatable, Sendable {
    enum Pattern: String, Sendable {
        case growing = "持续增长"
        case spike = "近期突增"
        case stable = "基本稳定"
        case shrinking = "持续缩小"
        case fluctuating = "波动"
    }

    static let significant: Int64 = 5 * 1024 * 1024
    static let maxSamples = 7
    let pattern: Pattern
    let sampleCount: Int
    let netChange: Int64
    let peakStart: Date
    let peakEnd: Date
    let peakChange: Int64

    /// The engine computes the consecutive calendar-day suffix once per report.
    init?(dates: ArraySlice<Date>, sizes: [Int64?]) {
        guard dates.count >= 4, dates.count <= Self.maxSamples,
              dates.endIndex == sizes.count, let end = dates.indices.last,
              let latest = sizes[end], latest >= 0 else { return nil }
        var first = end
        var increases = 0, decreases = 0
        var positiveBytes = 0.0
        var peakIndex = end
        var peak: Int64 = 0
        var minimum = latest, maximum = latest
        for i in dates.indices.dropLast().reversed() {
            guard let value = sizes[i], value >= 0, let next = sizes[i + 1] else { break }
            let change = next - value
            first = i
            minimum = min(minimum, value)
            maximum = max(maximum, value)
            if change >= Self.significant { increases += 1 }
            if change <= -Self.significant { decreases += 1 }
            if change > 0 { positiveBytes += Double(change) }
            if change > peak {
                peak = change
                peakIndex = i + 1
            }
        }
        guard end - first >= 3, let start = sizes[first] else { return nil }
        sampleCount = end - first + 1
        netChange = latest - start
        peakStart = dates[peakIndex - 1]
        peakEnd = dates[peakIndex]
        peakChange = peak
        if netChange >= 50 * 1024 * 1024 && Double(peak) >= positiveBytes * 0.7 {
            pattern = .spike
        } else if maximum - minimum < Self.significant {
            pattern = .stable
        } else if increases == sampleCount - 1 {
            pattern = .growing
        } else if decreases == sampleCount - 1 {
            pattern = .shrinking
        } else {
            pattern = .fluctuating
        }
    }
}

struct SpaceCulprit: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let category: SpaceCategory
    let bundleID: String?
    let appBundlePath: String?
    let currentSize: Int64
    let previousSize: Int64?
    var delta: Int64? { previousSize.map { currentSize - $0 } }
    let growthStreak: Int
    let primaryHotspotPath: String
    let primaryHotspotDelta: Int64?
    let locations: [SpaceCulpritLocation]
    var derivedDataProjects: [DerivedDataProject] = []
    var recentGrowth: RecentGrowth?

    // Attribution can carry forward a location's current bytes when its baseline depth is unknown.
    fileprivate var measuredDelta: Int64? {
        guard !locations.contains(where: { $0.previousSize == nil }) else { return nil }
        return delta
    }

    var growthRate: CulpritGrowthRate {
        guard let previousSize, let measuredDelta else { return .unavailable }
        if previousSize > 0 { return .ratio(Double(measuredDelta) / Double(previousSize)) }
        return currentSize > 0 ? .new : .unavailable
    }
}

struct DirectoryDeltaNode: Identifiable, Sendable {
    var id: String { path }
    let path: String
    let name: String
    let depth: Int
    let currentSize: Int64
    let previousSize: Int64?
    var totalDelta: Int64? { previousSize.map { currentSize - $0 } }
    let selfDelta: Int64?
    let ownerName: String?
    let ownerCategory: SpaceCategory?
    let children: [DirectoryDeltaNode]
}

struct SpaceCategorySummary: Equatable, Sendable {
    let category: SpaceCategory
    let size: Int64
    let delta: Int64?
}

struct SpaceInsightsReport: Sendable {
    let current: DiskSnapshot
    let baseline: DiskSnapshot?
    let window: ComparisonWindow
    let comparableSnapshots: [DiskSnapshot]
    let homePath: String
    let scannedCurrentTotal: Int64
    let scannedPreviousTotal: Int64?
    var scannedNetDelta: Int64? { scannedPreviousTotal.map { scannedCurrentTotal - $0 } }
    var volumeNetDelta: Int64? {
        baseline.map {
            (current.totalSize - current.availableSize) - ($0.totalSize - $0.availableSize)
        }
    }
    var unscannedSystemDelta: Int64? {
        guard let v = volumeNetDelta, let s = scannedNetDelta else { return nil }
        return v - s
    }
    let categoryTotals: [SpaceCategory: SpaceCategorySummary]
    let culprits: [SpaceCulprit]
    let maxCulpritSize: Int64
    let rootNodes: [DirectoryDeltaNode]
    let directoryNodeCount: Int
    let historyDates: [Date]
    let culpritSeriesByID: [String: [Int64?]]

    var allDirectoryNodes: [DirectoryDeltaNode] {
        var flattened: [DirectoryDeltaNode] = []
        flattened.reserveCapacity(directoryNodeCount)
        func collect(_ node: DirectoryDeltaNode) {
            for child in node.children {
                collect(child)
            }
            flattened.append(node)
        }
        for root in rootNodes {
            collect(root)
        }
        return flattened
    }

    func abbreviatedPath(_ path: String) -> String {
        if path == homePath { return "~" }
        if !homePath.isEmpty, path.hasPrefix(homePath + "/") {
            return "~" + path.dropFirst(homePath.count)
        }
        return path
    }

    func filteredCulprits(
        category: SpaceCategory?,
        filter: ChangeFilter,
        sort: UsageColumnSort,
        search: String
    ) -> [SpaceCulprit] {
        filteredCulprits(category: category, filter: filter, overviewSort: .usage(sort), search: search)
    }

    func dailyChange(for culprit: SpaceCulprit) -> Double? {
        guard let baseline, let delta = culprit.measuredDelta else { return nil }
        let elapsed = current.date.timeIntervalSince(baseline.date)
        // Don't extrapolate a short installation or build to a full day.
        if window == .pinned && elapsed < 86_400 { return nil }
        guard elapsed > 0 else { return nil }
        return Double(delta) * 86_400 / elapsed
    }

    func filteredCulprits(
        category: SpaceCategory?,
        filter: ChangeFilter,
        overviewSort: OverviewColumnSort,
        search: String
    ) -> [SpaceCulprit] {
        var base = category == nil ? culprits : culprits.filter { $0.category == category }
        if !search.isEmpty {
            base = base.filter { culprit in
                culprit.name.localizedCaseInsensitiveContains(search) ||
                    culprit.primaryHotspotPath.localizedCaseInsensitiveContains(search) ||
                    culprit.locations.contains {
                        $0.path.localizedCaseInsensitiveContains(search) ||
                            $0.hotspotPath.localizedCaseInsensitiveContains(search)
                    }
            }
        }
        if filter == .spike {
            base = base.filter { $0.recentGrowth?.pattern == .spike }
        } else if baseline != nil {
            switch filter {
            case .all, .spike:
                break
            case .increased:
                base = base.filter { ($0.delta ?? 0) > 0 }
            case .decreased:
                base = base.filter { ($0.delta ?? 0) < 0 }
            case .streak:
                base = base.filter { $0.growthStreak >= 2 }
            }
        }
        let effectiveSort = overviewSort.resolved(hasBaseline: baseline != nil)
        return base.sorted { lhs, rhs in
            if filter == .streak, effectiveSort == .usage(.deltaDescending), lhs.growthStreak != rhs.growthStreak {
                return lhs.growthStreak > rhs.growthStreak
            }
            switch effectiveSort {
            case .usage(.sizeDescending):
                break
            case .usage(.sizeAscending):
                return lhs.currentSize == rhs.currentSize ? lhs.id < rhs.id : lhs.currentSize < rhs.currentSize
            case .usage(.deltaDescending):
                let l = lhs.delta ?? Int64.min, r = rhs.delta ?? Int64.min
                if l != r { return l > r }
            case .usage(.deltaAscending):
                let l = lhs.delta ?? Int64.max, r = rhs.delta ?? Int64.max
                if l != r { return l < r }
            case .growthRateAscending, .growthRateDescending:
                switch (lhs.growthRate, rhs.growthRate) {
                case let (.ratio(left), .ratio(right)):
                    if left != right { return effectiveSort == .growthRateAscending ? left < right : left > right }
                case (.ratio, _), (.new, .unavailable): return true
                case (_, .ratio), (.unavailable, .new): return false
                case (.new, .new), (.unavailable, .unavailable): break
                }
            }
            return lhs.currentSize == rhs.currentSize ? lhs.id < rhs.id : lhs.currentSize > rhs.currentSize
        }
    }

    func filteredTreeRoots(filter: ChangeFilter) -> [DirectoryDeltaNode] {
        guard baseline != nil, filter == .increased || filter == .decreased else {
            return rootNodes
        }
        func prune(_ node: DirectoryDeltaNode) -> DirectoryDeltaNode? {
            let keptChildren = node.children.compactMap(prune)
            let matchesSelf: Bool = {
                guard let delta = node.totalDelta else { return false }
                return filter == .increased ? delta > 0 : delta < 0
            }()
            guard !keptChildren.isEmpty || matchesSelf else { return nil }
            return DirectoryDeltaNode(
                path: node.path,
                name: node.name,
                depth: node.depth,
                currentSize: node.currentSize,
                previousSize: node.previousSize,
                selfDelta: node.selfDelta,
                ownerName: node.ownerName,
                ownerCategory: node.ownerCategory,
                children: keptChildren
            )
        }
        return rootNodes.compactMap(prune)
    }

    func sortedTreeNodes(_ nodes: [DirectoryDeltaNode], sort: UsageColumnSort) -> [DirectoryDeltaNode] {
        let effectiveSort = baseline == nil && sort.isDeltaColumn ? .sizeDescending : sort
        return nodes.sorted { lhs, rhs in
            switch effectiveSort {
            case .sizeDescending:
                return lhs.currentSize == rhs.currentSize ? lhs.path < rhs.path : lhs.currentSize > rhs.currentSize
            case .sizeAscending:
                return lhs.currentSize == rhs.currentSize ? lhs.path < rhs.path : lhs.currentSize < rhs.currentSize
            case .deltaDescending:
                let l = lhs.totalDelta ?? Int64.min, r = rhs.totalDelta ?? Int64.min
                if l != r { return l > r }
                return lhs.currentSize == rhs.currentSize ? lhs.path < rhs.path : lhs.currentSize > rhs.currentSize
            case .deltaAscending:
                let l = lhs.totalDelta ?? Int64.max, r = rhs.totalDelta ?? Int64.max
                if l != r { return l < r }
                return lhs.currentSize == rhs.currentSize ? lhs.path < rhs.path : lhs.currentSize > rhs.currentSize
            }
        }
    }

    func searchDirectories(_ query: String, filter: ChangeFilter, sort: UsageColumnSort) -> [DirectoryDeltaNode] {
        guard !query.isEmpty else { return [] }
        var matched: [DirectoryDeltaNode] = []
        func visit(_ node: DirectoryDeltaNode) {
            let isMatch = node.name.localizedCaseInsensitiveContains(query) ||
                node.path.localizedCaseInsensitiveContains(query) ||
                (node.ownerName?.localizedCaseInsensitiveContains(query) ?? false)
            if isMatch {
                let passesFilter: Bool
                if baseline == nil {
                    passesFilter = true
                } else {
                    switch filter {
                    case .increased:
                        passesFilter = (node.totalDelta ?? 0) > 0
                    case .decreased:
                        passesFilter = (node.totalDelta ?? 0) < 0
                    case .all, .streak, .spike:
                        passesFilter = true
                    }
                }
                if passesFilter {
                    matched.append(node)
                }
            }
            for child in node.children {
                visit(child)
            }
        }
        for root in rootNodes {
            visit(root)
        }
        return sortedTreeNodes(matched, sort: sort)
    }

    func autoExpandedAncestors(
        in roots: [DirectoryDeltaNode],
        filter: ChangeFilter,
        minMagnitude: Int64 = 50 * 1024 * 1024
    ) -> Set<String> {
        func collect(threshold: Int64) -> Set<String> {
            var expanded: Set<String> = []
            func matches(_ delta: Int64?) -> Bool {
                guard let delta else { return false }
                switch filter {
                case .increased: return delta >= threshold
                case .decreased: return delta <= -threshold
                case .all, .streak, .spike: return abs(delta) >= threshold
                }
            }
            func visit(_ node: DirectoryDeltaNode) -> Bool {
                var childHit = false
                for child in node.children {
                    if visit(child) {
                        childHit = true
                    }
                }
                if childHit {
                    expanded.insert(node.path)
                }
                return childHit || matches(node.totalDelta)
            }
            for root in roots {
                _ = visit(root)
                expanded.insert(root.path)
            }
            return expanded
        }

        let primary = collect(threshold: minMagnitude)
        let rootPaths = Set(roots.map(\.path))
        if (filter == .increased || filter == .decreased) && primary.isSubset(of: rootPaths) && minMagnitude > 1 {
            return collect(threshold: 1)
        }
        return primary
    }

    func ancestors(of targetPath: String) -> Set<String> {
        let normalized = SpaceAttributionEngine.normalizePath(targetPath)
        var result: Set<String> = []
        var cursor = normalized
        while cursor.count > 1 {
            let parent = SpaceAttributionEngine.parentPath(cursor)
            if parent == cursor { break }
            result.insert(parent)
            cursor = parent
        }
        return result
    }

    func historyPoints(for culprit: SpaceCulprit) -> [(Date, Int64)] {
        if window == .pinned {
            let latest = (current.date, culprit.currentSize)
            guard let baseline, let before = culprit.previousSize, culprit.measuredDelta != nil else {
                return [latest]
            }
            return [(baseline.date, before), latest]
        }
        if let series = culpritSeriesByID[culprit.id], series.count == historyDates.count {
            return zip(historyDates, series).compactMap { date, size in
                size.map { (date, $0) }
            }
        }
        let snapshots = comparableSnapshots + [current]
        return snapshots.map { snapshot in
            guard let analysis = snapshot.analysis else { return (snapshot.date, 0) }
            var total: Int64 = 0
            for loc in culprit.locations {
                total += analysis.entrySize(forID: "directory:" + loc.path)
            }
            if total == 0 {
                total = analysis.entrySize(forID: culprit.id)
            }
            return (snapshot.date, total)
        }
    }
}
