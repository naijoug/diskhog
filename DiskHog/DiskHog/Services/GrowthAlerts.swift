import AppKit
import UserNotifications

struct GrowthWatch: Codable, Identifiable, Equatable {
    enum Target: Codable, Equatable {
        case owner(String)
        case directory(String)

        var id: String {
            switch self {
            case .owner(let key): return "owner:" + key
            case .directory(let path): return "path:" + path
            }
        }
    }

    struct Hit: Codable, Equatable {
        let snapshotID: UUID
        let start: Date
        let end: Date
        let bytes: Int64
        var unread = true
    }

    let target: Target
    let name: String
    var thresholdMB: Int64
    var lastHit: Hit?
    var id: String { target.id }
    static let thresholdRange: ClosedRange<Int64> = 1...1_000_000_000
}

@MainActor
final class GrowthAlerts: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    private let defaults: UserDefaults?
    private let storageKey = "growthWatches.v1"
    private let notificationKey = "sendGrowthNotifications"
    @Published private(set) var watches: [GrowthWatch] = []
    @Published private(set) var notificationsEnabled = false
    @Published private(set) var notificationError: String?

    var unreadCount: Int { watches.filter { $0.lastHit?.unread == true }.count }
    var supportsNotifications: Bool { defaults === UserDefaults.standard }

    init(defaults: UserDefaults?) {
        self.defaults = defaults
        super.init()
        if let data = defaults?.data(forKey: storageKey),
           let stored = try? JSONDecoder().decode([GrowthWatch].self, from: data) {
            watches = stored.filter { GrowthWatch.thresholdRange.contains($0.thresholdMB) }
        }
        if supportsNotifications {
            notificationsEnabled = defaults?.bool(forKey: notificationKey) == true
            UNUserNotificationCenter.current().delegate = self
        }
    }

    private func persist() {
        defaults?.set(try? JSONEncoder().encode(watches), forKey: storageKey)
    }

    func save(target: GrowthWatch.Target, name: String, thresholdMB: Int64) {
        guard GrowthWatch.thresholdRange.contains(thresholdMB) else { return }
        if let index = watches.firstIndex(where: { $0.target == target }) {
            watches[index].thresholdMB = thresholdMB
        } else {
            watches.append(GrowthWatch(target: target, name: name, thresholdMB: thresholdMB))
        }
        persist()
    }

    func remove(_ target: GrowthWatch.Target) {
        watches.removeAll { $0.target == target }
        persist()
    }

    func markRead() {
        guard unreadCount > 0 else { return }
        for index in watches.indices { watches[index].lastHit?.unread = false }
        persist()
    }

    // Only the immediately preceding automatic record can justify an alert.
    func evaluate(saved: DiskSnapshot, history: [DiskSnapshot], storage: any SnapshotStoring) async {
        guard !watches.isEmpty, saved.source == .automatic, !saved.isSummaryOnly,
              history.contains(where: { $0.id == saved.id }),
              let previous = history.filter({ $0.source == .automatic && $0.date < saved.date })
                .max(by: { $0.date < $1.date }),
              !Calendar.current.isDate(previous.date, inSameDayAs: saved.date),
              let analysis = saved.analysis, let priorAnalysis = previous.analysis,
              analysis.isComparable(to: priorAnalysis) else { return }

        let baseline: DiskSnapshot
        if previous.isSummaryOnly {
            guard let full = try? await storage.loadSnapshot(id: previous.id),
                  !full.isSummaryOnly, full.id == previous.id else { return }
            baseline = full
        } else {
            baseline = previous
        }
        let targets = watches.map(\.target)
        let changes = await Task.detached(priority: .utility) {
            Self.deltas(for: targets, current: saved, previous: baseline)
        }.value
        guard !Task.isCancelled else { return }

        var triggered: [GrowthWatch] = []
        for index in watches.indices {
            let watch = watches[index]
            guard let change = changes[watch.id], change >= watch.thresholdMB * 1_000_000,
                  watch.lastHit?.snapshotID != saved.id,
                  watch.lastHit.map({ $0.end < saved.date }) ?? true else { continue }
            watches[index].lastHit = GrowthWatch.Hit(snapshotID: saved.id, start: previous.date,
                                                      end: saved.date, bytes: change)
            triggered.append(watches[index])
        }
        guard !triggered.isEmpty else { return }
        persist()
        if notificationsEnabled {
            for watch in triggered { await notify(watch) }
        }
    }

    private nonisolated static func deltas(for targets: [GrowthWatch.Target], current: DiskSnapshot,
                                            previous: DiskSnapshot) -> [String: Int64] {
        let report = SpaceAttributionEngine.makeReport(current: current, window: .previousRecord, history: [previous])
        let keys = Set(targets.map(\.id))
        var results: [String: Int64] = [:]
        for owner in report.culprits {
            let key = GrowthWatch.Target.owner(owner.id).id
            if keys.contains(key), owner.locations.allSatisfy({ $0.previousSize != nil }) {
                results[key] = owner.delta
            }
        }
        func visit(_ node: DirectoryDeltaNode) {
            let key = GrowthWatch.Target.directory(node.path).id
            if keys.contains(key) { results[key] = node.totalDelta }
            node.children.forEach(visit)
        }
        report.rootNodes.forEach(visit)
        return results
    }

    func setNotifications(_ enabled: Bool) async {
        guard supportsNotifications else { return }
        notificationError = nil
        do {
            if enabled {
                notificationsEnabled = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert])
                if !notificationsEnabled { notificationError = "请在系统设置中允许 DiskHog 发送通知。" }
            } else {
                notificationsEnabled = false
            }
            defaults?.set(notificationsEnabled, forKey: notificationKey)
        } catch {
            notificationError = error.localizedDescription
        }
    }

    private func notify(_ watch: GrowthWatch) async {
        guard let hit = watch.lastHit else { return }
        let content = UNMutableNotificationContent()
        content.title = "\(watch.name) 增长了 \(growthBytes(hit.bytes))"
        content.body = "\(hit.start.formatted(date: .abbreviated, time: .shortened)) → \(hit.end.formatted(date: .abbreviated, time: .shortened))"
        do {
            let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
            try await UNUserNotificationCenter.current().add(request)
        } catch {
            notificationError = error.localizedDescription
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                             willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                             didReceive response: UNNotificationResponse) async {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier else { return }
        let title = response.notification.request.content.title
        let dates = response.notification.request.content.body
        await MainActor.run {
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.messageText = title
            alert.informativeText = "自动记录对比 · " + dates
            alert.runModal()
        }
    }
}
