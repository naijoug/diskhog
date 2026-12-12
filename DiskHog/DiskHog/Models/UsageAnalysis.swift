import Foundation

/// Persisted aggregates use paths/bundle identifiers, never the browsing tree's random UUIDs.
struct UsageEntry: Codable, Identifiable, Equatable {
    enum Kind: String, Codable { case application, directory }
    struct Location: Codable, Equatable {
        let path: String
        let size: Int64
        let reason: String
    }
    private static let directoryPrefix = "directory:"
    private static let defaultDirectoryReason = "目录汇总"

    let id: String
    private let storedName: String?
    let kind: Kind
    let size: Int64
    private let storedLocations: [Location]?

    private enum CodingKeys: String, CodingKey {
        case id, name, kind, size, locations
    }

    var name: String {
        storedName ?? Self.defaultName(forID: id, kind: kind)
    }

    var directoryPath: String? {
        guard kind == .directory else { return nil }
        if id.hasPrefix(Self.directoryPrefix) {
            return String(id.dropFirst(Self.directoryPrefix.count))
        }
        return storedLocations?.first?.path
    }

    var locations: [Location] {
        if let storedLocations {
            return storedLocations
        }
        let derivedPath = id.hasPrefix(Self.directoryPrefix)
            ? String(id.dropFirst(Self.directoryPrefix.count))
            : id
        return [Location(path: derivedPath, size: size, reason: Self.defaultDirectoryReason)]
    }

    private init(
        id: String,
        storedName: String?,
        kind: Kind,
        size: Int64,
        storedLocations: [Location]?
    ) {
        self.id = id
        self.storedName = storedName
        self.kind = kind
        self.size = size
        self.storedLocations = storedLocations
    }

    init(id: String, name: String, kind: Kind, size: Int64, locations: [Location]) {
        if kind == .directory,
           id.hasPrefix(Self.directoryPrefix),
           id.count > Self.directoryPrefix.count {
            let derivedPath = String(id.dropFirst(Self.directoryPrefix.count))
            let derivedName = Self.lastPathComponent(derivedPath)
            let customName = (name == derivedName) ? nil : name
            let customLocations: [Location]?
            if locations.count == 1,
               locations[0].path == derivedPath,
               locations[0].size == size,
               locations[0].reason == Self.defaultDirectoryReason {
                customLocations = nil
            } else {
                customLocations = locations
            }
            self.init(
                id: id,
                storedName: customName,
                kind: kind,
                size: size,
                storedLocations: customLocations
            )
        } else {
            self.init(
                id: id,
                storedName: name,
                kind: kind,
                size: size,
                storedLocations: locations
            )
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedID = try container.decode(String.self, forKey: .id)
        let decodedKind = try container.decode(Kind.self, forKey: .kind)
        let decodedSize = try container.decode(Int64.self, forKey: .size)
        let decodedName = try container.decodeIfPresent(String.self, forKey: .name)
        let decodedLocations = try container.decodeIfPresent([Location].self, forKey: .locations)

        if decodedKind == .directory,
           decodedLocations == nil,
           decodedID.hasPrefix(Self.directoryPrefix),
           decodedID.count > Self.directoryPrefix.count {
            let derivedPath = String(decodedID.dropFirst(Self.directoryPrefix.count))
            let derivedName = Self.lastPathComponent(derivedPath)
            let customName: String?
            if let decodedName, decodedName != derivedName {
                customName = decodedName
            } else {
                customName = nil
            }
            self.init(
                id: decodedID,
                storedName: customName,
                kind: decodedKind,
                size: decodedSize,
                storedLocations: nil
            )
        } else {
            let resolvedName = decodedName ?? Self.defaultName(forID: decodedID, kind: decodedKind)
            let resolvedLocations: [Location]
            if let decodedLocations {
                resolvedLocations = decodedLocations
            } else if decodedKind == .directory {
                let derivedPath = decodedID.hasPrefix(Self.directoryPrefix)
                    ? String(decodedID.dropFirst(Self.directoryPrefix.count))
                    : decodedID
                resolvedLocations = [Location(path: derivedPath, size: decodedSize, reason: Self.defaultDirectoryReason)]
            } else {
                resolvedLocations = []
            }
            self.init(
                id: decodedID,
                name: resolvedName,
                kind: decodedKind,
                size: decodedSize,
                locations: resolvedLocations
            )
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(kind, forKey: .kind)
        try container.encode(size, forKey: .size)
        if let storedName {
            try container.encode(storedName, forKey: .name)
        }
        if let storedLocations {
            try container.encode(storedLocations, forKey: .locations)
        }
    }

    static func == (lhs: UsageEntry, rhs: UsageEntry) -> Bool {
        guard lhs.id == rhs.id,
              lhs.kind == rhs.kind,
              lhs.size == rhs.size,
              lhs.name == rhs.name else {
            return false
        }
        if lhs.storedLocations == nil && rhs.storedLocations == nil {
            return true
        }
        return lhs.locations == rhs.locations
    }

    private static func defaultName(forID identifier: String, kind: Kind) -> String {
        if kind == .directory, identifier.hasPrefix(directoryPrefix), identifier.count > directoryPrefix.count {
            return lastPathComponent(String(identifier.dropFirst(directoryPrefix.count)))
        }
        return identifier
    }

    private static func lastPathComponent(_ path: String) -> String {
        guard path.count > 1 else { return path }
        var trimmed = path
        while trimmed.count > 1 && trimmed.hasSuffix("/") {
            trimmed.removeLast()
        }
        guard trimmed.count > 1, let slashIndex = trimmed.lastIndex(of: "/") else {
            return trimmed
        }
        return String(trimmed[trimmed.index(after: slashIndex)...])
    }
}

struct UsageAnalysis: Codable, Equatable {
    let version: Int
    let volumeID: String
    let scope: [String]
    let metric: String
    let startedAt: Date
    let entries: [UsageEntry]
    /// Direct DerivedData directory path → WorkspacePath. Sizes live in entries.
    /// nil means project evidence wasn't collected. An empty map is a measured capture.
    let derivedDataWorkspaces: [String: String]?
    var isSummaryOnly: Bool = false

    private enum CodingKeys: String, CodingKey {
        case version, volumeID, scope, metric, startedAt, entries, derivedDataWorkspaces
    }

    init(
        version: Int,
        volumeID: String,
        scope: [String],
        metric: String,
        startedAt: Date,
        entries: [UsageEntry],
        derivedDataWorkspaces: [String: String]? = nil,
        isSummaryOnly: Bool = false
    ) {
        self.version = version
        self.volumeID = volumeID
        self.scope = scope
        self.metric = metric
        self.startedAt = startedAt
        self.entries = entries
        self.derivedDataWorkspaces = derivedDataWorkspaces
        self.isSummaryOnly = isSummaryOnly
    }

    func summarized() -> UsageAnalysis {
        UsageAnalysis(
            version: version,
            volumeID: volumeID,
            scope: scope,
            metric: metric,
            startedAt: startedAt,
            entries: [],
            isSummaryOnly: true
        )
    }

    func isComparable(to other: UsageAnalysis) -> Bool {
        version == other.version && volumeID == other.volumeID && scope == other.scope && metric == other.metric
    }

    func entrySize(forID id: String) -> Int64 {
        recordedSize(forID: id) ?? 0
    }

    func recordedSize(forID id: String) -> Int64? {
        var low = 0
        var high = entries.count - 1
        while low <= high {
            let mid = (low + high) / 2
            let midID = entries[mid].id
            if midID == id {
                return entries[mid].size
            } else if midID < id {
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return entries.first { $0.id == id }?.size
    }
}

struct UsageChange: Identifiable {
    let entry: UsageEntry
    let previousSize: Int64?
    var id: String { entry.id }
    var delta: Int64? { previousSize.map { entry.size - $0 } }
}

struct UsageComparison {
    let current: DiskSnapshot
    let previous: DiskSnapshot?
    let changes: [UsageChange]

    static func make(current: DiskSnapshot, history: [DiskSnapshot]) -> UsageComparison {
        guard let analysis = current.analysis else {
            return UsageComparison(current: current, previous: nil, changes: [])
        }
        let previous = history.filter {
            $0.id != current.id && $0.date < current.date && $0.source != .manual &&
                $0.analysis.map { analysis.isComparable(to: $0) } == true &&
                !Calendar.current.isDate($0.date, inSameDayAs: current.date)
        }.max { $0.date < $1.date }

        guard let previous, let previousEntries = previous.analysis?.entries else {
            var seen = Set<String>(minimumCapacity: analysis.entries.count)
            var result: [UsageChange] = []
            result.reserveCapacity(analysis.entries.count)
            for entry in analysis.entries where seen.insert(entry.id).inserted {
                result.append(UsageChange(entry: entry, previousSize: nil))
            }
            result.sort { $0.id < $1.id }
            return UsageComparison(current: current, previous: nil, changes: result)
        }

        var before = Dictionary(previousEntries.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var seenAfter = Set<String>(minimumCapacity: analysis.entries.count)
        var changes: [UsageChange] = []
        changes.reserveCapacity(max(analysis.entries.count, before.count))
        for entry in analysis.entries where seenAfter.insert(entry.id).inserted {
            let prevEntry = before.removeValue(forKey: entry.id)
            changes.append(UsageChange(entry: entry, previousSize: prevEntry?.size ?? 0))
        }
        for (_, removed) in before {
            let zeroEntry = UsageEntry(
                id: removed.id,
                name: removed.name,
                kind: removed.kind,
                size: 0,
                locations: removed.locations.map { .init(path: $0.path, size: 0, reason: $0.reason) }
            )
            changes.append(UsageChange(entry: zeroEntry, previousSize: removed.size))
        }
        changes.sort { $0.id < $1.id }
        return UsageComparison(current: current, previous: previous, changes: changes)
    }
}

struct UsagePreparedDashboard {
    let comparison: UsageComparison
    let appByGrowth: [UsageChange]
    let appBySize: [UsageChange]
    let appByRelease: [UsageChange]
    let dirByGrowth: [UsageChange]
    let dirBySize: [UsageChange]
    let dirByRelease: [UsageChange]
    let maxAppSize: Int64
    let maxDirSize: Int64

    func rows(kind: UsageEntry.Kind, sort: Int, search: String) -> [UsageChange] {
        let base: [UsageChange]
        switch (kind, sort) {
        case (.application, 1):
            base = appBySize
        case (.application, 2):
            base = comparison.previous == nil ? appBySize : appByRelease
        case (.application, _):
            base = comparison.previous == nil ? appBySize : appByGrowth
        case (.directory, 1):
            base = dirBySize
        case (.directory, 2):
            base = comparison.previous == nil ? dirBySize : dirByRelease
        case (.directory, _):
            base = comparison.previous == nil ? dirBySize : dirByGrowth
        }
        guard !search.isEmpty else { return base }
        return base.filter {
            $0.entry.name.localizedCaseInsensitiveContains(search) ||
                $0.entry.locations.contains { $0.path.localizedCaseInsensitiveContains(search) }
        }
    }

    func directoryBrowserRows(search: String) -> [UsageChange] {
        guard !search.isEmpty else { return dirBySize }
        return dirBySize.filter {
            $0.entry.name.localizedCaseInsensitiveContains(search) ||
                $0.entry.locations.contains { $0.path.localizedCaseInsensitiveContains(search) }
        }
    }

    static func make(current: DiskSnapshot, history: [DiskSnapshot]) -> UsagePreparedDashboard {
        let comparison = UsageComparison.make(current: current, history: history)
        var apps: [UsageChange] = []
        var dirs: [UsageChange] = []
        apps.reserveCapacity(256)
        dirs.reserveCapacity(comparison.changes.count)
        for change in comparison.changes {
            if change.entry.kind == .application {
                apps.append(change)
            } else {
                dirs.append(change)
            }
        }

        let appBySize = apps.sorted {
            $0.entry.size == $1.entry.size ? $0.id < $1.id : $0.entry.size > $1.entry.size
        }
        let dirBySize = dirs.sorted {
            $0.entry.size == $1.entry.size ? $0.id < $1.id : $0.entry.size > $1.entry.size
        }

        let appByGrowth: [UsageChange]
        let appByRelease: [UsageChange]
        let dirByGrowth: [UsageChange]
        let dirByRelease: [UsageChange]

        if comparison.previous == nil {
            appByGrowth = appBySize
            appByRelease = appBySize
            dirByGrowth = dirBySize
            dirByRelease = dirBySize
        } else {
            appByGrowth = apps.filter { ($0.delta ?? 0) > 0 }.sorted {
                let lhs = $0.delta ?? 0, rhs = $1.delta ?? 0
                return lhs == rhs ? $0.id < $1.id : lhs > rhs
            }
            appByRelease = apps.filter { ($0.delta ?? 0) < 0 }.sorted {
                let lhs = $0.delta ?? 0, rhs = $1.delta ?? 0
                return lhs == rhs ? $0.id < $1.id : lhs < rhs
            }
            dirByGrowth = dirs.filter { ($0.delta ?? 0) > 0 }.sorted {
                let lhs = $0.delta ?? 0, rhs = $1.delta ?? 0
                return lhs == rhs ? $0.id < $1.id : lhs > rhs
            }
            dirByRelease = dirs.filter { ($0.delta ?? 0) < 0 }.sorted {
                let lhs = $0.delta ?? 0, rhs = $1.delta ?? 0
                return lhs == rhs ? $0.id < $1.id : lhs < rhs
            }
        }

        return UsagePreparedDashboard(
            comparison: comparison,
            appByGrowth: appByGrowth,
            appBySize: appBySize,
            appByRelease: appByRelease,
            dirByGrowth: dirByGrowth,
            dirBySize: dirBySize,
            dirByRelease: dirByRelease,
            maxAppSize: max(1, appBySize.first?.entry.size ?? 1),
            maxDirSize: max(1, dirBySize.first?.entry.size ?? 1)
        )
    }
}
