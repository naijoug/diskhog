import Foundation

/// Persisted aggregates use paths/bundle identifiers, never the browsing tree's random UUIDs.
struct UsageEntry: Codable, Identifiable, Equatable {
    enum Kind: String, Codable { case application, directory }
    struct Location: Codable, Equatable {
        let path: String
        let size: Int64
        let reason: String
    }
    let id: String
    let name: String
    let kind: Kind
    let size: Int64
    let locations: [Location]
}

struct UsageAnalysis: Codable, Equatable {
    let version: Int
    let volumeID: String
    let scope: [String]
    let metric: String
    let startedAt: Date
    let entries: [UsageEntry]

    func isComparable(to other: UsageAnalysis) -> Bool {
        version == other.version && volumeID == other.volumeID && scope == other.scope && metric == other.metric
    }

    func entrySize(forID id: String) -> Int64 {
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
        return entries.first { $0.id == id }?.size ?? 0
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
