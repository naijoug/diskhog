import Foundation
import Darwin

enum SpaceAttributionEngine {
    static func discoveredSystemApplications() -> [InstalledApplication] {
        SpaceAttributionClassifier.discoveredSystemApplications()
    }

    static func makeReport(
        current: DiskSnapshot,
        window: ComparisonWindow,
        history: [DiskSnapshot],
        installedApplications: [InstalledApplication]? = nil
    ) -> SpaceInsightsReport {
        let comparable = ComparisonWindow.comparableHistory(for: current, in: history)
        let baseline = ComparisonWindow.resolveBaseline(for: current, window: window, history: history)
        return makeReport(
            current: current,
            baseline: baseline,
            window: window,
            comparableSnapshots: comparable,
            installedApplications: installedApplications
        )
    }

    static func makeReport(
        current: DiskSnapshot,
        baseline: DiskSnapshot?,
        window: ComparisonWindow,
        comparableSnapshots: [DiskSnapshot],
        shallowHistorySizes: [UUID: [String: Int64]] = [:],
        installedApplications: [InstalledApplication]? = nil
    ) -> SpaceInsightsReport {
        guard let analysis = current.analysis else {
            return SpaceInsightsReport(
                current: current.summarized(),
                baseline: baseline?.summarized(),
                window: window,
                comparableSnapshots: comparableSnapshots.map { $0.summarized() },
                homePath: normalizePath(FileManager.default.homeDirectoryForCurrentUser.path),
                scannedCurrentTotal: 0,
                scannedPreviousTotal: nil,
                categoryTotals: [:],
                culprits: [],
                maxCulpritSize: 1,
                rootNodes: [],
                directoryNodeCount: 0,
                historyDates: [],
                culpritSeriesByID: [:]
            )
        }

        let scopeRoots = analysis.scope.map(normalizePath).sorted()
        let homePath = inferHomePath(scope: scopeRoots, entries: analysis.entries)

        // 1. Collect directory sizes and application inventory from current & baseline snapshots.
        var currentDirSizes: [String: Int64] = [:]
        currentDirSizes.reserveCapacity(analysis.entries.count)
        var snapshotAppsByID: [String: InstalledApplication] = [:]
        var snapshotAppsByPath: [String: InstalledApplication] = [:]
        var snapshotAppEntries: [UsageEntry] = []

        for entry in analysis.entries {
            switch entry.kind {
            case .directory:
                let rawPath = entry.directoryPath ?? String(entry.id.dropFirst("directory:".count))
                let path = normalizePath(rawPath)
                currentDirSizes[path] = entry.size
            case .application:
                snapshotAppEntries.append(entry)
                let bundleID = String(entry.id.dropFirst("application:".count))
                let bundleLoc = entry.locations.first(where: { $0.path.hasSuffix(".app") })?.path ?? ""
                let app = InstalledApplication(bundleID: bundleID, name: entry.name, path: normalizePath(bundleLoc))
                snapshotAppsByID[bundleID] = app
                if !bundleLoc.isEmpty {
                    snapshotAppsByPath[normalizePath(bundleLoc)] = app
                }
            }
        }

        var prevDirSizes: [String: Int64] = [:]
        if let prevAnalysis = baseline?.analysis {
            prevDirSizes.reserveCapacity(prevAnalysis.entries.count)
            for entry in prevAnalysis.entries {
                switch entry.kind {
                case .directory:
                    let rawPath = entry.directoryPath ?? String(entry.id.dropFirst("directory:".count))
                    let path = normalizePath(rawPath)
                    prevDirSizes[path] = entry.size
                case .application:
                    let bundleID = String(entry.id.dropFirst("application:".count))
                    if snapshotAppsByID[bundleID] == nil {
                        let bundleLoc = entry.locations.first(where: { $0.path.hasSuffix(".app") })?.path ?? ""
                        let app = InstalledApplication(bundleID: bundleID, name: entry.name, path: normalizePath(bundleLoc))
                        snapshotAppsByID[bundleID] = app
                        if !bundleLoc.isEmpty {
                            snapshotAppsByPath[normalizePath(bundleLoc)] = app
                        }
                    }
                }
            }
        }

        // Supplement with discovered system applications unless caller explicitly injected a list.
        let extraApps = installedApplications ?? discoveredSystemApplications()
        for app in extraApps {
            if snapshotAppsByID[app.bundleID] == nil {
                snapshotAppsByID[app.bundleID] = app
            }
            let normPath = normalizePath(app.path)
            if !normPath.isEmpty && snapshotAppsByPath[normPath] == nil {
                snapshotAppsByPath[normPath] = app
            }
        }
        let appsByName = Dictionary(grouping: snapshotAppsByID.values, by: { $0.name })
        let allAppsSortedByBundleLen = snapshotAppsByID.values.sorted { $0.bundleID.count > $1.bundleID.count }

        // Ensure synthetic fixture application locations exist in currentDirSizes / prevDirSizes.
        for appEntry in snapshotAppEntries {
            for loc in appEntry.locations {
                let p = normalizePath(loc.path)
                if currentDirSizes[p] == nil {
                    currentDirSizes[p] = loc.size
                }
            }
        }
        if let prevAnalysis = baseline?.analysis {
            for entry in prevAnalysis.entries where entry.kind == .application {
                for loc in entry.locations {
                    let p = normalizePath(loc.path)
                    if prevDirSizes[p] == nil {
                        prevDirSizes[p] = loc.size
                    }
                }
            }
        }

        // Synthesize missing ancestor paths up to containing scope root for sparse/synthetic fixtures.
        let rootSet = Set(scopeRoots)
        var allPaths = Set(currentDirSizes.keys)
        allPaths.formUnion(prevDirSizes.keys)

        var synthesized: Set<String> = []
        for path in Array(allPaths) {
            guard let root = containingRoot(for: path, sortedRoots: scopeRoots) else { continue }
            var cursor = path
            while cursor != root && cursor.count > root.count {
                let parent = parentPath(cursor)
                if parent == cursor { break }
                if allPaths.insert(parent).inserted {
                    synthesized.insert(parent)
                }
                cursor = parent
            }
        }

        // Build parent -> children map.
        var childrenByParent: [String: [String]] = [:]
        childrenByParent.reserveCapacity(allPaths.count / 2 + 16)
        var activeRoots: [String] = []
        for path in allPaths {
            if rootSet.contains(path) {
                activeRoots.append(path)
                continue
            }
            let parent = parentPath(path)
            if allPaths.contains(parent) {
                childrenByParent[parent, default: []].append(path)
            } else {
                activeRoots.append(path)
            }
        }
        activeRoots.sort()

        // Fill synthesized intermediate parent sizes bottom-up (only for sparse fixtures where ancestors weren't stored).
        if !synthesized.isEmpty {
            let byDepthDesc = synthesized.sorted { pathDepth($0) > pathDepth($1) }
            for path in byDepthDesc {
                let kids = childrenByParent[path] ?? []
                if currentDirSizes[path] == nil {
                    currentDirSizes[path] = kids.reduce(0) { $0 + (currentDirSizes[$1] ?? 0) }
                }
                if baseline != nil, prevDirSizes[path] == nil {
                    prevDirSizes[path] = kids.reduce(0) { $0 + (prevDirSizes[$1] ?? 0) }
                }
            }
        }

        func previousSize(for path: String) -> Int64? {
            guard baseline != nil else { return nil }
            if let existing = prevDirSizes[path] { return existing }
            // Beyond level five only large hotspots are retained. A recorded
            // sibling does not establish that this path was empty.
            if let root = containingRoot(for: path, sortedRoots: scopeRoots),
               relativeDepth(of: path, under: root) > 5 {
                return nil
            }
            return 0
        }

        // 2. Top-down disjoint attribution pass.
        struct OwnerAccumulator {
            var name: String
            var category: SpaceCategory
            var bundleID: String?
            var appBundlePath: String?
            var locations: [SpaceCulpritLocation] = []
        }

        let classifier = SpaceAttributionClassifier(
            homePath: homePath,
            rootSet: rootSet,
            childrenByParent: childrenByParent,
            snapshotAppsByID: snapshotAppsByID,
            snapshotAppsByPath: snapshotAppsByPath,
            appsByName: appsByName,
            allAppsSortedByBundleLen: allAppsSortedByBundleLen
        )

        func findHotspot(under rootPath: String, rootDelta: Int64?, rootSize: Int64) -> (String, Int64?) {
            var currentPath = rootPath
            var currentDelta = rootDelta
            var currentSize = rootSize

            while let children = childrenByParent[currentPath], !children.isEmpty {
                if let delta = currentDelta, delta > 0 {
                    var bestChild: (String, Int64, Int64)?
                    for child in children {
                        let cSize = currentDirSizes[child] ?? 0
                        guard let cPrev = previousSize(for: child) else { continue }
                        let cDelta = cSize - cPrev
                        if cDelta > 0, bestChild == nil || cDelta > bestChild!.1 {
                            bestChild = (child, cDelta, cSize)
                        }
                    }
                    let threshold = max(1_000_000, Int64(Double(delta) * 0.6))
                    if let best = bestChild, best.1 >= threshold {
                        currentPath = best.0
                        currentDelta = best.1
                        currentSize = best.2
                        continue
                    }
                    break
                } else if currentSize > 0 {
                    var bestChild: (String, Int64)?
                    for child in children {
                        let cSize = currentDirSizes[child] ?? 0
                        if bestChild == nil || cSize > bestChild!.1 {
                            bestChild = (child, cSize)
                        }
                    }
                    if let best = bestChild, best.1 >= Int64(Double(currentSize) * 0.85) {
                        currentPath = best.0
                        currentSize = best.1
                        currentDelta = previousSize(for: best.0).map { best.1 - $0 }
                        continue
                    }
                    break
                } else {
                    break
                }
            }
            return (currentPath, currentDelta)
        }

        var accumulators: [String: OwnerAccumulator] = [:]
        var nodeOwnerMap: [String: (String, SpaceCategory)] = [:]

        func claimTree(_ path: String) {
            if classifier.isWrapperContainer(path) {
                for child in childrenByParent[path] ?? [] {
                    claimTree(child)
                }
                return
            }
            let match = classifier.classifyNode(path)
            nodeOwnerMap[path] = (match.name, match.category)
            let curSize = currentDirSizes[path] ?? 0
            let prevSize = previousSize(for: path)
            let delta = prevSize.map { curSize - $0 }
            let (hotspotPath, hotspotDelta) = findHotspot(under: path, rootDelta: delta, rootSize: curSize)
            let location = SpaceCulpritLocation(
                path: path,
                currentSize: curSize,
                previousSize: prevSize,
                reason: match.reason,
                hotspotPath: hotspotPath,
                hotspotDelta: hotspotDelta
            )
            if var existing = accumulators[match.id] {
                if existing.appBundlePath == nil, let appPath = match.appBundlePath {
                    existing.appBundlePath = appPath
                }
                existing.locations.append(location)
                accumulators[match.id] = existing
            } else {
                accumulators[match.id] = OwnerAccumulator(
                    name: match.name,
                    category: match.category,
                    bundleID: match.bundleID,
                    appBundlePath: match.appBundlePath,
                    locations: [location]
                )
            }
        }

        for root in activeRoots {
            claimTree(root)
        }

        // Streaks count successive observations. Pattern classification additionally
        // requires consecutive calendar days, even across daylight saving changes.
        let historyDates = comparableSnapshots.map(\.date) + [current.date]
        let calendar = Calendar.current
        var start = historyDates.count - 1
        while start > 0 && historyDates.count - start < RecentGrowth.maxSamples {
            let day = calendar.startOfDay(for: historyDates[start])
            guard let previousDay = calendar.date(byAdding: .day, value: -1, to: day),
                  calendar.isDate(historyDates[start - 1], inSameDayAs: previousDay) else { break }
            start -= 1
        }
        let recentDates = historyDates[start...]

        func historySeries(id: String, locations: [SpaceCulpritLocation], currentSize: Int64) -> [Int64?] {
            let paths = locations.map { location in
                let path = location.path
                let depth = containingRoot(for: path, sortedRoots: scopeRoots).map { relativeDepth(of: path, under: $0) }
                return (key: "directory:" + path, indexed: StorageService.includesInShallowIndex(path, roots: scopeRoots),
                        fullyScanned: (depth ?? 0) <= 5)
            }
            var series: [Int64?] = comparableSnapshots.map { snapshot -> Int64? in
                guard let analysis = snapshot.analysis else { return nil }
                let shallow = shallowHistorySizes[snapshot.id]
                if snapshot.isSummaryOnly && shallow == nil { return nil }
                var total: Int64 = 0
                for path in paths {
                    if snapshot.isSummaryOnly {
                        // A missing key only implies zero inside the index's coverage.
                        guard path.indexed else { return nil }
                        total += shallow?[path.key] ?? 0
                    } else if let size = analysis.recordedSize(forID: path.key) {
                        total += size
                    } else if !path.fullyScanned {
                        return nil
                    }
                }
                if total > 0 { return total }
                return snapshot.isSummaryOnly ? shallow?[id] ?? 0 : analysis.entrySize(forID: id)
            }
            series.append(currentSize)
            return series
        }

        var culprits: [SpaceCulprit] = []
        culprits.reserveCapacity(accumulators.count)
        var categorySizeMap: [SpaceCategory: Int64] = [:]
        var categoryPrevMap: [SpaceCategory: Int64] = [:]
        var culpritSeriesByID: [String: [Int64?]] = [:]
        culpritSeriesByID.reserveCapacity(accumulators.count)

        for (id, acc) in accumulators {
            let sortedLocations = acc.locations.sorted { lhs, rhs in
                let lAbs = abs(lhs.delta ?? 0), rAbs = abs(rhs.delta ?? 0)
                if lAbs != rAbs { return lAbs > rAbs }
                return lhs.currentSize == rhs.currentSize ? lhs.path < rhs.path : lhs.currentSize > rhs.currentSize
            }
            let totalSize = sortedLocations.reduce(0) { $0 + $1.currentSize }
            let totalPrev: Int64? = baseline == nil ? nil : sortedLocations.reduce(0) { $0 + ($1.previousSize ?? $1.currentSize) }

            let primaryLocation: SpaceCulpritLocation? = {
                if let growing = sortedLocations.filter({ ($0.delta ?? 0) > 0 }).max(by: { ($0.delta ?? 0) < ($1.delta ?? 0) }) {
                    return growing
                }
                return sortedLocations.max(by: { $0.currentSize < $1.currentSize })
            }()

            let series = historySeries(id: id, locations: sortedLocations, currentSize: totalSize)
            var streak = 0
            for i in series.indices.dropFirst().suffix(6).reversed() {
                guard let size = series[i], let prior = series[i - 1],
                      size - prior >= RecentGrowth.significant else { break }
                streak += 1
            }
            culpritSeriesByID[id] = series
            let culprit = SpaceCulprit(
                id: id,
                name: acc.name,
                category: acc.category,
                bundleID: acc.bundleID,
                appBundlePath: acc.appBundlePath,
                currentSize: totalSize,
                previousSize: totalPrev,
                growthStreak: streak,
                primaryHotspotPath: primaryLocation?.hotspotPath ?? sortedLocations.first?.path ?? "",
                primaryHotspotDelta: primaryLocation?.hotspotDelta ?? primaryLocation?.delta,
                locations: sortedLocations,
                derivedDataProjects: id == "tool:xcode" ? derivedDataProjects(
                    root: homePath + UsageAnalysisService.derivedDataSuffix,
                    childrenByParent: childrenByParent,
                    current: analysis, sizes: currentDirSizes,
                    baseline: baseline?.analysis, previousSizes: prevDirSizes
                ) : [],
                recentGrowth: window == .pinned ? nil : RecentGrowth(dates: recentDates, sizes: series)
            )
            culprits.append(culprit)
            categorySizeMap[acc.category, default: 0] += totalSize
            if let totalPrev {
                categoryPrevMap[acc.category, default: 0] += totalPrev
            }
        }

        var categoryTotals: [SpaceCategory: SpaceCategorySummary] = [:]
        for cat in SpaceCategory.allCases {
            let sz = categorySizeMap[cat] ?? 0
            let delta: Int64? = baseline == nil ? nil : sz - (categoryPrevMap[cat] ?? 0)
            categoryTotals[cat] = SpaceCategorySummary(category: cat, size: sz, delta: delta)
        }

        // 4. Build hierarchical DirectoryDeltaNode tree.
        var directoryNodeCount = 0

        func buildTree(_ path: String, depth: Int) -> DirectoryDeltaNode {
            let childPaths = childrenByParent[path] ?? []
            var childNodes: [DirectoryDeltaNode] = []
            childNodes.reserveCapacity(childPaths.count)
            for child in childPaths {
                childNodes.append(buildTree(child, depth: depth + 1))
            }
            let curSize = currentDirSizes[path] ?? 0
            let prevSize = previousSize(for: path)
            let totalDelta = prevSize.map { curSize - $0 }
            let selfDelta: Int64?
            if let totalDelta {
                if childNodes.isEmpty {
                    selfDelta = totalDelta
                } else {
                    let childDeltaSum = childNodes.reduce(Int64(0)) { $0 + ($1.totalDelta ?? 0) }
                    selfDelta = totalDelta - childDeltaSum
                }
            } else {
                selfDelta = nil
            }
            let owner = nodeOwnerMap[path]
            let node = DirectoryDeltaNode(
                path: path,
                name: path == homePath ? "个人目录 (~)" : lastComponent(path),
                depth: depth,
                currentSize: curSize,
                previousSize: prevSize,
                selfDelta: selfDelta,
                ownerName: owner?.0,
                ownerCategory: owner?.1,
                children: childNodes
            )
            directoryNodeCount += 1
            return node
        }

        let rootNodes = activeRoots.map { buildTree($0, depth: 0) }
        let scannedCurrentTotal = rootNodes.reduce(0) { $0 + $1.currentSize }
        let scannedPreviousTotal: Int64? = baseline == nil ? nil : rootNodes.reduce(0) { $0 + ($1.previousSize ?? 0) }
        let maxCulpritSize = max(1, culprits.map(\.currentSize).max() ?? 1)

        return SpaceInsightsReport(
            current: current.summarized(),
            baseline: baseline?.summarized(),
            window: window,
            comparableSnapshots: comparableSnapshots.map { $0.summarized() },
            homePath: homePath,
            scannedCurrentTotal: scannedCurrentTotal,
            scannedPreviousTotal: scannedPreviousTotal,
            categoryTotals: categoryTotals,
            culprits: culprits,
            maxCulpritSize: maxCulpritSize,
            rootNodes: rootNodes,
            directoryNodeCount: directoryNodeCount,
            historyDates: historyDates,
            culpritSeriesByID: culpritSeriesByID
        )
    }

    /// A breakdown of an already claimed subtree. Only depth-five directories are
    /// disjoint measurements. Deeper hotspot entries are already in their totals.
    private static func derivedDataProjects(
        root: String, childrenByParent: [String: [String]],
        current: UsageAnalysis, sizes: [String: Int64],
        baseline: UsageAnalysis?, previousSizes: [String: Int64]
    ) -> [DerivedDataProject] {
        guard let workspaces = current.derivedDataWorkspaces else { return [] }
        let previousWorkspaces = baseline?.derivedDataWorkspaces
        let comparable = previousWorkspaces != nil && baseline.map { current.isComparable(to: $0) } == true

        struct Group {
            var size: Int64 = 0
            var previous: Int64 = 0
            var sources: [DerivedDataProject.Source] = []
        }
        var groups: [String?: Group] = [:]
        var uncertain = Set<String?>()
        var direct = sizes[root] ?? 0
        var previousDirect = comparable ? previousSizes[root] ?? 0 : 0

        func add(_ path: String, size: Int64?, previous: Int64?) {
            let owner = size == nil ? previousWorkspaces?[path] : workspaces[path]
            if size != nil, previous != nil, owner != previousWorkspaces?[path] {
                // A metadata change on an existing directory isn't measured growth.
                uncertain.insert(owner)
                uncertain.insert(previousWorkspaces?[path])
            }
            groups[owner, default: Group()].size += size ?? 0
            groups[owner, default: Group()].previous += previous ?? 0
            groups[owner, default: Group()].sources.append(.init(
                path: path, isDirectFiles: path == root, isRemoved: size == nil
            ))
        }

        for path in childrenByParent[root] ?? [] {
            let size = sizes[path]
            let previous = comparable ? previousSizes[path] : nil
            guard size != nil || previous != nil else { continue }
            direct -= size ?? 0
            previousDirect -= previous ?? 0
            add(path, size: size, previous: previous)
        }
        // Files immediately under DerivedData are included in its total but have no directory row.
        if direct > 0 || previousDirect > 0 {
            add(root, size: direct > 0 ? direct : nil, previous: previousDirect > 0 ? previousDirect : nil)
        }

        return groups.map { owner, group in
            DerivedDataProject(
                workspacePath: owner, currentSize: group.size,
                previousSize: comparable && !uncertain.contains(owner) ? group.previous : nil,
                sources: group.sources.sorted { $0.path < $1.path }
            )
        }.sorted {
            if ($0.delta ?? 0) != ($1.delta ?? 0) { return ($0.delta ?? 0) > ($1.delta ?? 0) }
            if $0.currentSize != $1.currentSize { return $0.currentSize > $1.currentSize }
            return $0.id < $1.id
        }
    }

    static func normalizePath(_ path: String) -> String {
        guard path.count > 1 else { return path }
        var result = path
        while result.count > 1 && result.hasSuffix("/") {
            result.removeLast()
        }
        return result
    }

    static func parentPath(_ path: String) -> String {
        guard path.count > 1, let slash = path.lastIndex(of: "/") else { return "/" }
        if slash == path.startIndex { return "/" }
        return String(path[..<slash])
    }

    static func lastComponent(_ path: String) -> String {
        guard path.count > 1, let slash = path.lastIndex(of: "/") else { return path }
        return String(path[path.index(after: slash)...])
    }

    private static func pathDepth(_ path: String) -> Int {
        path.utf8.reduce(0) { $0 + ($1 == 47 ? 1 : 0) }
    }

    private static func containingRoot(for path: String, sortedRoots: [String]) -> String? {
        var best: String?
        for root in sortedRoots {
            if path == root || path.hasPrefix(root + "/") {
                if best == nil || root.count > best!.count {
                    best = root
                }
            }
        }
        return best
    }

    private static func relativeDepth(of path: String, under root: String) -> Int {
        guard path != root, path.hasPrefix(root + "/") else { return 0 }
        let tail = path.dropFirst(root.count + 1)
        return tail.utf8.reduce(1) { $0 + ($1 == 47 ? 1 : 0) }
    }

    private static func inferHomePath(scope: [String], entries: [UsageEntry]) -> String {
        if let usersRoot = scope.first(where: { $0.hasPrefix("/Users/") }) {
            return usersRoot
        }
        for root in scope where root != "/Applications" && root != "/Library" && !root.hasPrefix("/private/var/folders") && !root.hasPrefix("/var/folders") {
            let libraryID = "directory:" + root + "/Library"
            if entries.contains(where: { $0.id == libraryID }) {
                return root
            }
        }
        if let nonSystem = scope.first(where: { $0 != "/Applications" && $0 != "/Library" && !$0.hasPrefix("/private/var/folders") && !$0.hasPrefix("/var/folders") }) {
            return nonSystem
        }
        return normalizePath(FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path)
    }
}

@MainActor
final class SpaceInsightsCoordinator: ObservableObject {
    private struct CacheKey: Hashable {
        let currentID: UUID
        let baselineID: UUID?
        let historyCount: Int
        let window: ComparisonWindow
    }

    @Published var window: ComparisonWindow {
        didSet {
            if window != .pinned { lastHistoryWindow = window }
            if let key = window.storageKey {
                defaults?.set(key, forKey: "preferredComparisonWindow")
            }
        }
    }
    @Published private(set) var report: SpaceInsightsReport?
    @Published private(set) var isComputing = false
    @Published private(set) var pinnedSnapshot: DiskSnapshot?
    @Published private(set) var comparisonError: String?
    @Published private var pinRequest: UUID?
    var isPinning: Bool { pinRequest != nil }
    private var lastHistoryWindow: ComparisonWindow
    private var currentID: UUID?

    private let defaults: UserDefaults?
    private let maxCacheEntries = 2
    private var cache: [CacheKey: SpaceInsightsReport] = [:]
    private var cacheOrder: [CacheKey] = []
    private var computeTask: Task<Void, Never>?
    private var isWindowOpen = true

    init(defaults: UserDefaults? = .standard) {
        self.defaults = defaults
        let initial = ComparisonWindow(storageKey: defaults?.string(forKey: "preferredComparisonWindow"))
        self.window = initial
        self.lastHistoryWindow = initial
    }

    // Keep exactly one complete record while the window is open. The next manual
    // scan replaces latest_manual.json, so retaining only its ID would lose it.
    func pinCurrent(storage: any SnapshotStoring) async {
        guard isWindowOpen, !isComputing, !isPinning, pinnedSnapshot == nil,
              let current = report?.current, current.id == currentID,
              let analysis = current.analysis else { return }
        let request = UUID()
        pinRequest = request
        comparisonError = nil
        let loaded = try? await storage.loadSnapshot(id: current.id)
        guard pinRequest == request else { return }
        pinRequest = nil
        guard !Task.isCancelled, isWindowOpen, currentID == current.id else { return }
        guard let loaded, loaded.id == current.id, !loaded.isSummaryOnly,
              loaded.analysis?.isComparable(to: analysis) == true else {
            comparisonError = "无法读取完整记录，请重新扫描后再固定起点。"
            return
        }
        pinnedSnapshot = loaded
        window = .pinned
    }

    func clearPin() {
        pinRequest = nil
        pinnedSnapshot = nil
        comparisonError = nil
        if window == .pinned { window = lastHistoryWindow }
        cacheOrder.removeAll { $0.window == .pinned }
        cache = cache.filter { $0.key.window != .pinned }
    }

    func setWindowOpen(
        _ isOpen: Bool,
        current: DiskSnapshot? = nil,
        history: [DiskSnapshot] = [],
        storage: (any SnapshotStoring)? = nil
    ) {
        if !isOpen {
            isWindowOpen = false
            clearPin()
            computeTask?.cancel()
            computeTask = nil
            isComputing = false
            cache.removeAll(keepingCapacity: false)
            cacheOrder.removeAll(keepingCapacity: false)
            report = nil
            Darwin.malloc_zone_pressure_relief(nil, 0)
            return
        }
        let wasClosed = !isWindowOpen
        isWindowOpen = true
        if wasClosed || report == nil {
            update(current: current, history: history, storage: storage)
        }
    }

    private func insertCache(_ built: SpaceInsightsReport, for key: CacheKey) {
        cache[key] = built
        cacheOrder.removeAll { $0 == key }
        cacheOrder.append(key)
        while cacheOrder.count > maxCacheEntries {
            let evicted = cacheOrder.removeFirst()
            cache.removeValue(forKey: evicted)
        }
    }

    func update(current: DiskSnapshot?, history: [DiskSnapshot], storage: (any SnapshotStoring)? = nil) {
        guard isWindowOpen else { return }
        if currentID != current?.id {
            currentID = current?.id
            pinRequest = nil
        }
        comparisonError = nil
        guard let current else {
            computeTask?.cancel()
            isComputing = false
            report = nil
            return
        }
        let comparable = ComparisonWindow.comparableHistory(for: current, in: history)
        let baseline = ComparisonWindow.resolveBaseline(for: current, window: window, history: history,
                                                        pinned: pinnedSnapshot)
        let key = CacheKey(currentID: current.id, baselineID: baseline?.id, historyCount: history.count, window: window)
        if let cached = cache[key] {
            computeTask?.cancel()
            isComputing = false
            report = cached
            return
        }

        let requiresHydration = current.isSummaryOnly ||
            (baseline?.isSummaryOnly == true) ||
            comparable.contains(where: \.isSummaryOnly)

        if !requiresHydration && (current.analysis?.entries.count ?? 0) < 2_500 {
            computeTask?.cancel()
            isComputing = false
            let built = SpaceAttributionEngine.makeReport(
                current: current,
                baseline: baseline,
                window: window,
                comparableSnapshots: comparable
            )
            insertCache(built, for: key)
            report = built
            return
        }

        computeTask?.cancel()
        isComputing = true
        let activeWindow = window
        computeTask = Task {
            let built = await Task.detached(priority: .userInitiated) { () -> SpaceInsightsReport? in
                let hydratedCurrent: DiskSnapshot
                if current.isSummaryOnly, let storage, let loaded = try? await storage.loadSnapshot(id: current.id) {
                    hydratedCurrent = loaded
                } else {
                    hydratedCurrent = current
                }
                let hydratedBaseline: DiskSnapshot?
                if let baseline {
                    if baseline.isSummaryOnly, let storage, let loaded = try? await storage.loadSnapshot(id: baseline.id) {
                        hydratedBaseline = loaded
                    } else {
                        hydratedBaseline = baseline
                    }
                } else {
                    hydratedBaseline = nil
                }
                // Unavailable detail is not evidence that a directory disappeared.
                guard !hydratedCurrent.isSummaryOnly, hydratedCurrent.id == current.id,
                      hydratedBaseline?.isSummaryOnly != true, hydratedBaseline?.id == baseline?.id else { return nil }
                if let previous = hydratedBaseline?.analysis,
                   hydratedCurrent.analysis?.isComparable(to: previous) != true { return nil }
                let summaryComparableIDs = Set(comparable.filter(\.isSummaryOnly).map(\.id))
                let shallowSizes: [UUID: [String: Int64]]
                if !summaryComparableIDs.isEmpty, let storage {
                    shallowSizes = (try? await storage.loadShallowEntrySizes(snapshotIDs: summaryComparableIDs)) ?? [:]
                } else {
                    shallowSizes = [:]
                }
                let computed = autoreleasepool {
                    SpaceAttributionEngine.makeReport(
                        current: hydratedCurrent,
                        baseline: hydratedBaseline,
                        window: activeWindow,
                        comparableSnapshots: comparable,
                        shallowHistorySizes: shallowSizes
                    )
                }
                Darwin.malloc_zone_pressure_relief(nil, 0)
                return computed
            }.value
            guard !Task.isCancelled, self.isWindowOpen, window == activeWindow else { return }
            guard let built else {
                report = nil
                isComputing = false
                comparisonError = "无法读取完整的对比记录，请重试或重新扫描。"
                return
            }
            self.insertCache(built, for: key)
            report = built
            isComputing = false
        }
    }
}
