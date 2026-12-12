import XCTest
@testable import DiskHog

final class ProjectAttributionTests: XCTestCase {
    private let home = "/Users/fixture"
    private var root: String { home + "/Library/Developer/Xcode/DerivedData" }
    private let first = "/Repos/One/App.xcodeproj"
    private let second = "/Repos/Two/App.xcworkspace"

    private func snapshot(_ day: Int, sizes: [String: Int64], workspaces: [String: String]?,
                          direct: Int64 = 0, metric: String = "allocated") -> DiskSnapshot {
        func directory(_ path: String, _ size: Int64) -> UsageEntry {
            UsageEntry(id: "directory:" + path, name: (path as NSString).lastPathComponent,
                       kind: .directory, size: size, locations: [.init(path: path, size: size, reason: "目录汇总")])
        }
        let total = sizes.values.reduce(direct, +)
        var entries = sizes.map { directory(root + "/" + $0.key, $0.value) }
        if let size = sizes["A"] { entries.append(directory(root + "/A/Build", size)) }
        entries.append(directory(root, total))
        entries.append(directory(home + "/Library/Developer/Xcode", total + 100))
        entries.append(directory(home + "/Library/Caches/com.apple.dt.Xcode", 50))
        let date = Date(timeIntervalSince1970: 1_760_000_000 + Double(day) * 86_400)
        let evidence = workspaces.map { map in
            Dictionary(uniqueKeysWithValues: map.map { (root + "/" + $0.key, $0.value) })
        }
        let analysis = UsageAnalysis(version: 1, volumeID: "disk", scope: [home], metric: metric, startedAt: date,
                                     entries: entries.sorted { $0.id < $1.id }, derivedDataWorkspaces: evidence)
        return DiskSnapshot(date: date, totalSize: 10000, availableSize: 5000, topItems: [],
                            source: .automatic, analysis: analysis)
    }

    private func report(_ current: DiskSnapshot, _ history: [DiskSnapshot] = []) -> SpaceInsightsReport {
        SpaceAttributionEngine.makeReport(current: current, window: .previousRecord,
                                          history: history, installedApplications: [])
    }

    func testMeasuredGrowthMergesPathsButSeparatesSameNamedProjectsAndCountsParentOnce() throws {
        let evidence = ["A": first, "A2": first, "B": second]
        let old = snapshot(0, sizes: ["A": 10, "A2": 20, "B": 80, "Shared": 10], workspaces: evidence, direct: 2)
        let new = snapshot(1, sizes: ["A": 60, "A2": 40, "B": 70, "Shared": 15], workspaces: evidence, direct: 4)
        let result = report(new, [old])
        let xcode = try XCTUnwrap(result.culprits.first { $0.id == "tool:xcode" })
        XCTAssertEqual(xcode.currentSize, 339)
        XCTAssertEqual(xcode.delta, 67)
        XCTAssertEqual(xcode.locations.count, 2)
        XCTAssertEqual(result.categoryTotals[.developerTool]?.size, 339)
        XCTAssertEqual(result.categoryTotals[.developerTool]?.delta, 67)
        let projects = xcode.derivedDataProjects
        XCTAssertEqual(projects.count, 3)
        XCTAssertEqual(projects.map(\.currentSize).reduce(0, +), 189)
        let one = try XCTUnwrap(projects.first { $0.workspacePath == first })
        let two = try XCTUnwrap(projects.first { $0.workspacePath == second })
        XCTAssertEqual(one.name, "App")
        XCTAssertEqual(two.name, "App")
        XCTAssertNotEqual(one.id, two.id)
        XCTAssertEqual(one.delta, 70)
        XCTAssertEqual(one.sources.map(\.path), [root + "/A", root + "/A2"])
        XCTAssertEqual(two.delta, -10)
        let unknown = try XCTUnwrap(projects.first { $0.workspacePath == nil })
        XCTAssertEqual(unknown.name, "未识别项目")
        XCTAssertEqual(unknown.delta, 7)
        XCTAssertEqual(unknown.sources.first(where: \.isDirectFiles)?.path, root)
    }

    func testAddedAndRemovedProjectsAndChangedOwnership() throws {
        let old = snapshot(0, sizes: ["A": 20, "Shared": 25], workspaces: ["A": first])
        let new = snapshot(1, sizes: ["B": 45, "Shared": 30], workspaces: ["B": second])
        let projects = try XCTUnwrap(report(new, [old]).culprits.first?.derivedDataProjects)
        let removed = try XCTUnwrap(projects.first { $0.workspacePath == first })
        XCTAssertEqual(removed.delta, -20)
        XCTAssertEqual(removed.sources.first?.isRemoved, true)
        XCTAssertEqual(projects.first { $0.workspacePath == second }?.delta, 45)
        XCTAssertEqual(projects.first { $0.workspacePath == nil }?.delta, 5)

        let changed = snapshot(2, sizes: ["B": 45, "Shared": 30], workspaces: [:])
        let unknown = try XCTUnwrap(report(changed, [new]).culprits.first?.derivedDataProjects.first)
        XCTAssertEqual(unknown.currentSize, 75)
        XCTAssertNil(unknown.delta)
    }

    func testOldJSONAndMissingOrIncompatibleBaselineDoNotInventProjectGrowth() throws {
        let data = try JSONEncoder().encode(snapshot(0, sizes: ["A": 20], workspaces: nil))
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("derivedDataWorkspaces"))
        let old = try JSONDecoder().decode(DiskSnapshot.self, from: data)
        let new = snapshot(1, sizes: ["A": 80], workspaces: ["A": first])
        XCTAssertEqual(report(old).culprits.first?.derivedDataProjects, [])
        XCTAssertEqual(report(new, [old]).culprits.first?.delta, 60)
        let logical = snapshot(0, sizes: ["A": 10], workspaces: ["A": first], metric: "logical")
        for history in [[], [old], [logical]] {
            let project = try XCTUnwrap(report(new, history).culprits.first?.derivedDataProjects.first)
            XCTAssertEqual(project.currentSize, 80)
            XCTAssertNil(project.delta)
        }
    }

    @MainActor
    func testCapturePersistsOnlyDirectMetadataAndNeverReopensItForReports() async throws {
        // Keep this temporary home outside /var/folders, which is classified as a Darwin cache.
        let fixture = URL(fileURLWithPath: "/tmp/DiskHog-" + UUID().uuidString, isDirectory: true)
        let fm = FileManager.default
        defer { try? fm.removeItem(at: fixture) }
        let derived = fixture.appendingPathComponent("Library/Developer/Xcode/DerivedData")
        func plist(_ folder: String) throws -> URL {
            let directory = derived.appendingPathComponent(folder)
            try fm.createDirectory(at: directory, withIntermediateDirectories: true)
            return directory.appendingPathComponent("info.plist")
        }
        let good = try plist("Opaque")
        let data = try PropertyListEncoder().encode(["WorkspacePath": first])
        try data.write(to: good)
        try data.write(to: plist("Opaque/Build"))
        try Data("invalid".utf8).write(to: plist("App-abcdefghijklmnopqrstuvwxyzaa"))
        try fm.createSymbolicLink(at: plist("Linked"), withDestinationURL: good)
        try Data(repeating: 1, count: 65537).write(to: plist("Large"))
        try fm.createDirectory(at: derived.appendingPathComponent("Shared"), withIntermediateDirectories: true)
        let scanner = DiskScanService(homeDirectory: fixture, measurement: .logical, hasFullDiskAccessProvider: { true })
        let capture = UsageCaptureService(scanner: scanner, home: fixture, roots: [fixture])
        let saved = try await capture.capture(startedAt: Date()) { _ in }.snapshot
        let encoded = try JSONEncoder().encode(saved)
        try PropertyListEncoder().encode(["WorkspacePath": second]).write(to: good)
        let loaded = try JSONDecoder().decode(DiskSnapshot.self, from: encoded)
        XCTAssertNil(loaded.summarized().analysis?.derivedDataWorkspaces)
        let projects = try XCTUnwrap(report(loaded).culprits.first { $0.id == "tool:xcode" }?.derivedDataProjects)
        XCTAssertEqual(projects.count, 2)
        let known = try XCTUnwrap(projects.first { $0.workspacePath == first })
        XCTAssertEqual(known.currentSize, Int64(data.count * 2))
        XCTAssertEqual(known.sources.map(\.path), [good.deletingLastPathComponent().path])
        XCTAssertEqual(projects.first { $0.workspacePath == nil }?.sources.count, 4)
    }
}
