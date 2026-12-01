import Foundation
import Combine

struct VolumeCapacity: Sendable {
    let volumeID: String
    let total: Int64
    let free: Int64
    let important: Int64?
    let measuredAt: Date

    var used: Int64 { total - free }
    var usedRatio: Double { Double(used) / Double(total) }

    static func read(at url: URL) async throws -> VolumeCapacity {
        try await Task.detached(priority: .utility) {
            // A fresh URL avoids reusing Foundation's cached resource values.
            let volume = URL(fileURLWithPath: url.path)
            let values = try volume.resourceValues(forKeys: [
                .volumeUUIDStringKey, .volumeTotalCapacityKey, .volumeAvailableCapacityKey,
                .volumeAvailableCapacityForImportantUsageKey
            ])
            guard let total = values.volumeTotalCapacity, let free = values.volumeAvailableCapacity,
                  total > 0, (0...total).contains(free) else {
                throw DiskHogError.scanFailed(reason: "无法读取磁盘容量")
            }
            let important = values.volumeAvailableCapacityForImportantUsage.flatMap {
                (Int64(free)...Int64(total)).contains($0) ? $0 : nil
            }
            return VolumeCapacity(volumeID: values.volumeUUIDString ?? volume.path,
                                  total: Int64(total), free: Int64(free), important: important, measuredAt: Date())
        }.value
    }
}

@MainActor
final class VolumeCapacityMonitor: ObservableObject {
    @Published private(set) var latest: VolumeCapacity?
    @Published private(set) var readFailed = false
    private let read: @MainActor () async throws -> VolumeCapacity
    private var pending: Task<Void, Never>?

    init(read: @escaping @MainActor () async throws -> VolumeCapacity = {
        try await VolumeCapacity.read(at: FileManager.default.homeDirectoryForCurrentUser.resolvingSymlinksInPath())
    }) {
        self.read = read
    }

    @discardableResult
    func refresh() -> Task<Void, Never> {
        if let pending { return pending }
        let task = Task {
            do {
                latest = try await read()
                readFailed = false
            } catch {
                readFailed = true
            }
            pending = nil
        }
        pending = task
        return task
    }
}
