import Foundation

/// Forecast from recorded volume free bytes. Directory totals and reclaimable space
/// have different meanings and never participate in this series.
struct CapacityForecast {
    enum Status: Equatable {
        case estimated(days: Int)
        case reached
        case invalidRecord
        case unknownVolume
        case stale
        case insufficient
        case sparse
        case notDeclining
        case jump
        case unstable
        case beyondHorizon
    }

    struct Observation {
        let date: Date
        let free: Int64
    }

    let observations: [Observation]
    let status: Status

    private static let day: TimeInterval = 86_400
    private static let window = 14 * day
    private static let maximumGap = 3 * day

    init(history: [DiskSnapshot], current: DiskSnapshot, thresholdBytes: Int64,
         now: Date = Date(), calendar: Calendar = .current) {
        guard current.date <= now, current.totalSize > 0,
              (0...current.totalSize).contains(current.availableSize) else {
            observations = []
            status = .invalidRecord
            return
        }
        let latest = Observation(date: current.date, free: current.availableSize)
        guard let analysis = current.analysis,
              !analysis.volumeID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            observations = [latest]
            status = .unknownVolume
            return
        }

        // The displayed capture (including a manual preview) anchors the estimate.
        // Older days contribute only their automatic baseline, once per local day.
        var days = [calendar.startOfDay(for: current.date): latest]
        let cutoff = current.date.addingTimeInterval(-Self.window)
        for record in history where record.source != .manual && record.id != current.id &&
            record.date >= cutoff && record.date < current.date &&
            record.totalSize == current.totalSize && (0...record.totalSize).contains(record.availableSize) &&
            record.analysis.map({ analysis.isComparable(to: $0) }) == true {
            let day = calendar.startOfDay(for: record.date)
            if let existing = days[day], existing.date >= record.date { continue }
            days[day] = Observation(date: record.date, free: record.availableSize)
        }
        observations = days.values.sorted { $0.date < $1.date }
        status = Self.estimate(observations, threshold: thresholdBytes, now: now)
    }

    private static func estimate(_ points: [Observation], threshold: Int64, now: Date) -> Status {
        guard let first = points.first, let last = points.last else { return .invalidRecord }
        let age = now.timeIntervalSince(last.date)
        guard age <= maximumGap else { return .stale }
        guard last.free > threshold else { return .reached }
        let steps = zip(points, points.dropFirst())
        guard !steps.contains(where: { $1.date.timeIntervalSince($0.date) > maximumGap }) else {
            return .sparse
        }
        guard points.count >= 8, last.date.timeIntervalSince(first.date) >= 7 * day else {
            return .insufficient
        }

        // Least squares on elapsed days and bytes consumed. Anchor the projection
        // at the measured endpoint, not the fitted line's predicted free space.
        let count = Double(points.count)
        let x = points.map { $0.date.timeIntervalSince(first.date) / day }
        let y = points.map { Double(first.free - $0.free) }
        let meanX = x.reduce(0, +) / count
        let meanY = y.reduce(0, +) / count
        var xx = 0.0, xy = 0.0, yy = 0.0
        for index in points.indices {
            let dx = x[index] - meanX
            let dy = y[index] - meanY
            xx += dx * dx
            xy += dx * dy
            yy += dy * dy
        }
        guard xy > 0, last.free < first.free else { return .notDeclining }
        let rate = xy / xx
        // A single step off trend by more than three days' consumption
        // can make even a high R² misleading after a cleanup or download.
        for (a, b) in steps {
            let elapsed = b.date.timeIntervalSince(a.date) / day
            if abs(Double(a.free - b.free) / rate - elapsed) > 3 { return .jump }
        }
        guard last.free < points[points.count - 2].free else { return .notDeclining }
        let middle = points[points.count / 2]
        let recentRate = Double(middle.free - last.free) / (last.date.timeIntervalSince(middle.date) / day)
        let rSquared = xy * xy / (xx * yy)
        guard rSquared >= 0.90, abs(recentRate / rate - 1) <= 0.35 else { return .unstable }

        let days = (Double(last.free) - Double(threshold)) / rate
        guard days <= 14 else { return .beyondHorizon }
        guard days * day > age else { return .stale }
        return .estimated(days: Int(ceil(days)))
    }
}
