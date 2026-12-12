import XCTest
@testable import DiskHog

final class CapacityForecastTests: XCTestCase {
    private let gb: Int64 = 1_000_000_000
    private let day: TimeInterval = 86_400
    private let origin = Date(timeIntervalSince1970: 1_700_006_400) // UTC midnight
    private var calendar: Calendar {
        var result = Calendar(identifier: .gregorian)
        result.timeZone = TimeZone(secondsFromGMT: 0)!
        return result
    }

    private func snapshot(_ offset: Double, _ freeGB: Int64, volume: String = "home",
                          metric: String = "allocated", source: DiskSnapshot.Source = .automatic,
                          total: Int64 = 500) -> DiskSnapshot {
        let date = origin.addingTimeInterval(offset * day)
        let analysis = UsageAnalysis(version: 1, volumeID: volume, scope: ["/home"], metric: metric,
                                     startedAt: date, entries: [], isSummaryOnly: true)
        return DiskSnapshot(date: date, totalSize: total * gb, availableSize: freeGB * gb,
                            topItems: [], source: source, analysis: analysis,
                            availableForImportantUsage: 400 * gb)
    }

    private func forecast(_ records: [DiskSnapshot], thresholdGB: Int64 = 20,
                          age: Double = 0) -> CapacityForecast {
        let current = records.last!
        return CapacityForecast(history: records.reversed(), current: current, thresholdBytes: thresholdGB * gb,
                                now: current.date.addingTimeInterval(age * day), calendar: calendar)
    }

    private func daily(_ values: [Int64]) -> [DiskSnapshot] {
        values.enumerated().map { snapshot(Double($0.offset), $0.element) }
    }

    func testElapsedDaysAndMeasuredFreeSpaceDetermineCrossing() {
        // The last measurement is halfway through the day. Reclaimable space
        // and scanned directory totals are constant throughout.
        let records = [0, 1, 2, 4, 5, 6, 7, 8.5].map { snapshot($0, 48 - Int64(2 * $0)) }
        let result = forecast(records)
        XCTAssertEqual(result.status, .estimated(days: 6))
        XCTAssertEqual(result.observations.first?.date, origin)
        XCTAssertEqual(result.observations.last?.date, records.last?.date)
        XCTAssertEqual(forecast(records, thresholdGB: 30).status, .estimated(days: 1))
        XCTAssertEqual(forecast(records, thresholdGB: 31).status, .reached)
        XCTAssertEqual(forecast(records, thresholdGB: 50).status, .reached)
    }

    func testCurrentPreviewAnchorsOnceAndHistoryMustBeComparable() {
        let baseline = daily([37, 36, 35, 34, 33, 32, 31])
        let preview = snapshot(7, 30, source: .manual)
        let noise = [
            snapshot(-1, 90, volume: "external"), snapshot(-2, 70, metric: "logical"),
            snapshot(-3, 120, total: 250), snapshot(-4, 100, source: .manual),
            snapshot(-5, -1), snapshot(-6, 501), snapshot(-8, 60),
            snapshot(5.5, 100, source: .manual), snapshot(8, 100), baseline[0], preview
        ]
        let result = forecast(baseline + noise + [preview])
        XCTAssertEqual(result.status, .estimated(days: 10))
        XCTAssertEqual(result.observations.count, 8)
        XCTAssertEqual(result.observations.map(\.free), (baseline + [preview]).map(\.availableSize))
    }

    func testUnknownVolumeInvalidValuesAndOutdatedReadingsAreWithheld() {
        var legacy = snapshot(9, 30)
        legacy.analysis = nil
        XCTAssertEqual(forecast([legacy]).status, .unknownVolume)
        XCTAssertEqual(forecast([snapshot(9, 30, volume: " ")]).status, .unknownVolume)
        XCTAssertEqual(forecast([snapshot(9, -1)]).status, .invalidRecord)
        XCTAssertEqual(forecast([snapshot(9, 501)]).status, .invalidRecord)
        XCTAssertEqual(forecast([snapshot(9, 30)], age: -1).status, .invalidRecord)
        let stable = daily([28, 27, 26, 25, 24, 23, 22, 21])
        XCTAssertEqual(forecast(stable, age: 1).status, .stale)
        XCTAssertEqual(forecast(stable, thresholdGB: 10, age: 4).status, .stale)
    }

    func testDenseSameDaySamplesCannotReplaceDailyHistoryOrBridgeGaps() {
        let burst = (0..<12).map { snapshot(Double($0) / 24, 60 - Int64($0)) }
        let limited = forecast(burst)
        XCTAssertEqual(limited.status, .insufficient)
        XCTAssertEqual(limited.observations.count, 1)
        let gap = daily([40, 39, 38, 37, 36, 35, 34, 33]) + [snapshot(11, 29)]
        let result = forecast(gap)
        XCTAssertEqual(result.status, .sparse)
        XCTAssertEqual(result.observations.first?.free, 40 * gb)
        XCTAssertEqual(result.observations.last?.free, 29 * gb)
    }

    func testReboundFlatJumpAndChangingRatesGiveReasonsInsteadOfDays() {
        XCTAssertEqual(forecast(daily([23, 24, 25, 26, 27, 28, 29, 30])).status, .notDeclining)
        XCTAssertEqual(forecast(daily([37, 36, 35, 34, 33, 32, 31, 32])).status, .notDeclining)
        XCTAssertEqual(forecast(daily(Array(repeating: 30, count: 9))).status, .notDeclining)
        XCTAssertEqual(forecast(daily([60, 59, 58, 57, 56, 55, 54, 30])).status, .jump)
        XCTAssertEqual(forecast(daily([60, 57, 54, 51, 48, 45, 42, 52])).status, .jump)
        XCTAssertEqual(forecast(daily([46, 42, 38, 34, 30, 29, 28, 27, 26])).status, .unstable)
    }

    func testRollingPredictionsUseOnlyPastRecordsAndStopAtTwoWeeks() {
        let history = (0...40).map { snapshot(Double($0), 60 - Int64($0)) }
        for cutoff in 7..<40 {
            let current = history[cutoff]
            let result = CapacityForecast(history: history, current: current, thresholdBytes: 20 * gb,
                                          now: current.date, calendar: calendar)
            XCTAssertEqual(result.observations.count, min(cutoff + 1, 15))
            let actual = history.firstIndex { $0.availableSize <= 20 * gb }! - cutoff
            XCTAssertEqual(result.status, actual > 14 ? .beyondHorizon : .estimated(days: actual))
        }
    }
}
