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
        let before = Dictionary((previous?.analysis?.entries ?? []).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let after = Dictionary(analysis.entries.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let changes = Set(before.keys).union(after.keys).sorted().compactMap { id -> UsageChange? in
            guard let entry = after[id] ?? before[id] else { return nil }
            let currentEntry = after[id] ?? UsageEntry(id: entry.id, name: entry.name, kind: entry.kind,
                                                       size: 0, locations: entry.locations.map {
                .init(path: $0.path, size: 0, reason: $0.reason)
            })
            return UsageChange(entry: currentEntry, previousSize: previous == nil ? nil : (before[id]?.size ?? 0))
        }
        return UsageComparison(current: current, previous: previous, changes: changes)
    }
}
