import XCTest
@testable import DiskHog

final class GrowthAlertTests: XCTestCase {
    private let path = "/Users/demo/Library/Containers/com.example.editor"
    private let owner = "application:com.example.editor"

    private func snapshot(_ day: Int, size: Int64, source: DiskSnapshot.Source = .automatic,
                          metric: String = "allocated-bytes-v3-depth5-same-device") -> DiskSnapshot {
        let date = Date(timeIntervalSince1970: 1_760_000_000 + Double(day) * 86_400)
        let locations = [UsageEntry.Location(path: path, size: size, reason: "Containers")]
        let entries = [
            UsageEntry(id: owner, name: "Editor", kind: .application, size: size, locations: locations),
            UsageEntry(id: "directory:" + path, name: "Container", kind: .directory, size: size, locations: locations)
        ]
        let analysis = UsageAnalysis(version: 1, volumeID: "home", scope: ["/Users/demo"],
                                     metric: metric, startedAt: date, entries: entries)
        return DiskSnapshot(date: date, totalSize: 100_000_000_000, availableSize: 80_000_000_000 - size,
                            topItems: [], source: source, analysis: analysis)
    }

    @MainActor
    func testAlertsHydrateAutomaticBaselineAndDeduplicateAfterRestart() async throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let alerts = GrowthAlerts(defaults: defaults)
        let storage = InMemoryStorageService()
        let baseline = snapshot(0, size: 20)
        let manual = snapshot(1, size: 3_000_000_000, source: .manual)
        let current = snapshot(2, size: 3_000_000_020)
        try storage.saveSnapshot(baseline)
        let history = [current.summarized(), manual, baseline.summarized()]
        alerts.save(target: .owner(owner), name: "Editor", thresholdMB: 2000)
        alerts.save(target: .directory(path), name: "Container", thresholdMB: 3000)
        await alerts.evaluate(saved: current, history: history, storage: storage)
        XCTAssertEqual(alerts.unreadCount, 2)
        for watch in alerts.watches {
            XCTAssertEqual(watch.lastHit?.start, baseline.date)
            XCTAssertEqual(watch.lastHit?.end, current.date)
            XCTAssertEqual(watch.lastHit?.bytes, 3_000_000_000)
        }
        alerts.markRead()
        let reopened = GrowthAlerts(defaults: defaults)
        await reopened.evaluate(saved: current, history: history, storage: storage)
        XCTAssertEqual(reopened.watches.count, 2)
        XCTAssertEqual(reopened.unreadCount, 0)
        reopened.remove(.directory(path))
        reopened.save(target: .owner(owner), name: "Editor", thresholdMB: 500)
        XCTAssertEqual(GrowthAlerts(defaults: defaults).watches.map(\.thresholdMB), [500])
    }

    @MainActor
    func testSkipMissingBaselineManualChangesAndScopeBreak() async {
        let alerts = GrowthAlerts(defaults: nil)
        let storage = InMemoryStorageService()
        let first = snapshot(0, size: 1)
        let changed = snapshot(1, size: 100, metric: "logical")
        let manual = snapshot(2, size: 4_000_000_000, source: .manual)
        let current = snapshot(3, size: 4_000_000_000)
        alerts.save(target: .directory(path), name: "Container", thresholdMB: 0)
        XCTAssertTrue(alerts.watches.isEmpty)
        alerts.save(target: .directory(path), name: "Container", thresholdMB: 2000)
        await alerts.evaluate(saved: first, history: [first], storage: storage)
        await alerts.evaluate(saved: manual, history: [manual, first], storage: storage)
        await alerts.evaluate(saved: current, history: [current, changed, first], storage: storage)
        await alerts.evaluate(saved: current, history: [first], storage: storage)
        await alerts.evaluate(saved: current, history: [current, first.summarized()], storage: storage)
        XCTAssertNil(alerts.watches.first?.lastHit)
    }

    @MainActor
    func testDirectoryWatchDoesNotTreatMissingDeepHotspotAsZero() async {
        let parent = "/Users/demo/a/b/c/d/e"
        let target = parent + "/watched"
        func record(_ day: Int, watched: Int64?) -> DiskSnapshot {
            let date = Date(timeIntervalSince1970: 1_760_000_000 + Double(day) * 86_400)
            // The scanner retains only large directories below level five.
            // A sibling can be present while the watched directory is below the cutoff.
            var sizes = [parent: 40_000_000 + (watched ?? 20_000_000), parent + "/other": 40_000_000]
            sizes[target] = watched
            let entries = sizes.map { path, size in
                UsageEntry(id: "directory:" + path, name: (path as NSString).lastPathComponent,
                           kind: .directory, size: size, locations: [.init(path: path, size: size, reason: "目录汇总")])
            }
            let analysis = UsageAnalysis(version: 1, volumeID: "home", scope: ["/Users/demo"],
                                         metric: "allocated-bytes-v3-depth5-same-device", startedAt: date, entries: entries)
            return DiskSnapshot(date: date, totalSize: 500_000_000, availableSize: 100_000_000,
                                topItems: [], source: .automatic, analysis: analysis)
        }

        let alerts = GrowthAlerts(defaults: nil)
        let storage = InMemoryStorageService()
        alerts.save(target: .directory(target), name: "watched", thresholdMB: 10)
        let first = record(0, watched: nil)
        let second = record(1, watched: 21_000_000)
        let third = record(2, watched: 31_000_000)
        await alerts.evaluate(saved: second, history: [second, first], storage: storage)
        XCTAssertNil(alerts.watches.first?.lastHit)
        await alerts.evaluate(saved: third, history: [third, second], storage: storage)
        XCTAssertEqual(alerts.watches.first?.lastHit?.bytes, 10_000_000)
    }

    @MainActor
    func testOnlySuccessfulDailyCaptureCanTriggerDirectoryWatch() async throws {
        let storage = InMemoryStorageService()
        let scanner = StorageServiceTests.MockDiskScanService()
        let home = FileManager.default.temporaryDirectory.standardizedFileURL.resolvingSymlinksInPath()
        let folder = home.appendingPathComponent("Projects")
        var today = Date()
        func configureScan(_ size: Int64) {
            let child = DiskItem(name: "Projects", path: folder, size: size, isDirectory: true, lastModified: today)
            scanner.scannedItems[home] = .success(DiskItem(name: "home", path: home, size: size, isDirectory: true,
                                                            children: [child], lastModified: today))
        }
        let capture = UsageCaptureService(scanner: scanner, home: home, roots: [home], now: { today })
        let scheduler = SnapshotScheduler(storageService: storage, scanService: scanner,
            permissionManager: StorageServiceTests.MockPermissionManager(), captureService: capture, now: { today })
        defer { scheduler.stop() }
        scheduler.growthAlerts.save(target: .directory(folder.path), name: "Projects", thresholdMB: 50)
        configureScan(1)
        scheduler.start(createImmediately: true)
        await scheduler.snapshotTask?.value
        configureScan(80_000_001)
        scheduler.scanNow()
        await scheduler.snapshotTask?.value
        XCTAssertEqual(scheduler.growthAlerts.unreadCount, 0)
        today = Calendar.current.date(byAdding: .day, value: 1, to: today)!
        scheduler.checkNow()
        await scheduler.snapshotTask?.value
        XCTAssertEqual(scheduler.growthAlerts.watches.first?.lastHit?.bytes, 80_000_000)
    }
}
