import XCTest
@testable import DiskHog

final class GrowthExportTests: XCTestCase {
    private let home = "/Users/测试,用户"

    private func snapshot(_ day: Int, _ sizes: [String: Int64], metric: String = "allocated-bytes") -> DiskSnapshot {
        let date = Date(timeIntervalSince1970: 1_704_110_400 + Double(day) * 86_400)
        let entries = sizes.map { name, size in
            let path = name.isEmpty ? home : home + "/" + name
            return UsageEntry(id: "directory:" + path, name: name, kind: .directory, size: size,
                              locations: [.init(path: path, size: size, reason: "目录汇总")])
        }
        let analysis = UsageAnalysis(version: 1, volumeID: "disk", scope: [home, "/Applications"],
                                     metric: metric, startedAt: date, entries: entries)
        return DiskSnapshot(date: date, totalSize: 1_000_000, availableSize: 500_000, topItems: [],
                            source: .automatic, analysis: analysis)
    }

    func testCustomBaselineExportsEveryMatchingRowInOverviewOrder() throws {
        var sizes: [String: Int64] = ["Unrelated": 1000, ".npm": 999]
        for index in 1...125 { sizes["Item\(index)"] = Int64(index) }
        let before = snapshot(0, sizes.mapValues { _ in 60 })
        let report = SpaceAttributionEngine.makeReport(
            current: snapshot(4, sizes), window: .custom(before.id),
            history: [before, snapshot(2, sizes)], installedApplications: []
        )
        let rows = report.filteredCulprits(category: .workspace, filter: .all,
                                           overviewSort: .growthRateAscending, search: "Item")
        let data = GrowthCSV.data(report: report, rows: rows, timeZone: try XCTUnwrap(TimeZone(secondsFromGMT: -28800)))
        XCTAssertTrue(data.starts(with: [0xEF, 0xBB, 0xBF]))
        let csv = try XCTUnwrap(String(data: data, encoding: .utf8))
        XCTAssertTrue(csv.hasSuffix("\r\n"))
        let lines = csv.components(separatedBy: "\r\n").dropFirst().dropLast()
        XCTAssertEqual(lines.count, 125)
        let metadata = "\"2024-01-05T04:00:00-08:00\",\"2024-01-01T04:00:00-08:00\",\"\(home)、/Applications\",\"allocated-bytes\""
        for (index, line) in zip(1...125, lines) {
            XCTAssertEqual(line, "\"Item\(index)\",\"个人\",\(index),60,\(index - 60),\(metadata)")
        }
    }

    func testFirstRecordEscapesQuotesCommasAndNewlinesAndLeavesComparisonBlank() {
        let current = snapshot(0, ["中文,\"项目\"\r\n下一行": 42], metric: "logical")
        let report = SpaceAttributionEngine.makeReport(current: current, window: .previousRecord,
                                                       history: [], installedApplications: [])
        let data = GrowthCSV.data(report: report, rows: report.culprits, timeZone: .gmt)
        let csv = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(csv.hasSuffix("\r\n\"中文,\"\"项目\"\"\r\n下一行\",\"个人\",42,,,\"2024-01-01T12:00:00Z\",\"\",\"\(home)、/Applications\",\"logical\"\r\n"))
    }

    func testFormulaPrefixesAreNeutralizedInNamesAndMetadata() {
        let prefixes = ["=", "+", "-", "@", "＝", "＋", "－", "＠", " \t=", "\r", "\n", "\t", "\u{FEFF}="]
        let sizes = Dictionary(uniqueKeysWithValues: prefixes.map { ($0 + "1+1", Int64(9)) })
        let report = SpaceAttributionEngine.makeReport(current: snapshot(0, sizes, metric: "=2+2"),
                                                       window: .previousRecord, history: [], installedApplications: [])
        let csv = String(decoding: GrowthCSV.data(report: report, rows: report.culprits), as: UTF8.self)
        for prefix in prefixes {
            XCTAssertTrue(csv.contains("\r\n\"'\(prefix)1+1\",\"个人\",9,,,"), "Prefix \(prefix.debugDescription)")
        }
        XCTAssertTrue(csv.hasSuffix(",\"'=2+2\"\r\n"))
    }

    func testParentShareUsesFullCurrentParentAfterPruningAndSearch() throws {
        let before = snapshot(0, ["": 30, "A": 2, "B": 6])
        let report = SpaceAttributionEngine.makeReport(current: snapshot(4, ["": 20, "A": 5, "B": 5]),
                                                       window: .previousRecord, history: [before], installedApplications: [])
        let root = try XCTUnwrap(report.rootNodes.first)
        XCTAssertEqual(root.children.map { VisibleDirectoryTreeRow(node: $0, parentSize: root.currentSize).parentShare },
                       [0.25, 0.25])
        let filtered = try XCTUnwrap(report.filteredTreeRoots(filter: .increased).first)
        XCTAssertEqual(filtered.children.map(\.name), ["A"])
        let child = try XCTUnwrap(filtered.children.first)
        XCTAssertEqual(VisibleDirectoryTreeRow(node: child, parentSize: filtered.currentSize).parentShare, 0.25)
        let matches = report.searchDirectories("/A", filter: .increased, sort: .sizeDescending)
        let rows = VisibleDirectoryTreeRow.searchRows(matches[...], in: report.rootNodes)
        XCTAssertEqual(rows.map(\.parentShare), [0.25])
    }

    func testParentShareHidesMissingOrZeroDenominatorsAndBoundsTheBar() throws {
        let report = SpaceAttributionEngine.makeReport(current: snapshot(0, ["": 20, "Empty": 0]),
                                                       window: .previousRecord, history: [], installedApplications: [])
        let root = try XCTUnwrap(report.rootNodes.first)
        let empty = try XCTUnwrap(root.children.first)
        XCTAssertNil(VisibleDirectoryTreeRow.searchRows([root], in: report.rootNodes).first?.parentShare)
        XCTAssertNil(VisibleDirectoryTreeRow(node: empty, parentSize: 0).parentShare)
        XCTAssertEqual(VisibleDirectoryTreeRow(node: empty, parentSize: 20).parentShare, 0)
        XCTAssertEqual(VisibleDirectoryTreeRow(node: root, parentSize: 10).parentShare, 1)
    }
}
