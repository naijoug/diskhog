import SwiftUI

struct CapacityForecastView: View {
    let history: [DiskSnapshot]
    let current: DiskSnapshot
    @AppStorage("capacityForecastThresholdGB") private var thresholdGB = 20

    var body: some View {
        let forecast = CapacityForecast(
            history: history, current: current, thresholdBytes: Int64(thresholdGB) * 1_000_000_000
        )
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                GrowthSectionHeader(
                    icon: "hourglass", color: .accentColor, title: "余量估算",
                    tooltip: "按近两周同一卷、同一口径的每日自动记录和本次记录估算。只看实测可用空间，不含可回收空间。"
                )
                Spacer(minLength: 8)
                Picker("余量阈值", selection: $thresholdGB) {
                    ForEach([5, 10, 20, 50, 100], id: \.self) { value in
                        Text("\(value) GB").tag(value)
                    }
                }
                .fixedSize()
                .accessibilityIdentifier("capacityForecastThreshold")
            }

            Text(message(for: forecast.status))
                .font(.callout.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("capacityForecastStatus")

            if let first = forecast.observations.first, let last = forecast.observations.last {
                Text(observationText(first: first, last: last, count: forecast.observations.count))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("capacityForecastObservations")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.primary.opacity(0.08)))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("capacityForecast")
    }

    private func observationText(first: CapacityForecast.Observation, last: CapacityForecast.Observation,
                                 count: Int) -> String {
        let end = last.date.formatted(date: .numeric, time: .omitted)
        guard count > 1 else { return "\(end) · 实测可用 \(growthBytes(last.free))" }
        let start = first.date.formatted(date: .numeric, time: .omitted)
        return "\(start) 至 \(end) · \(count) 次记录 · 实测可用 \(growthBytes(first.free)) → \(growthBytes(last.free))"
    }

    private func message(for status: CapacityForecast.Status) -> String {
        switch status {
        case .estimated(let days):
            return "按近期速度，从最新记录起约 \(days) 天后，可用空间将降至 \(thresholdGB) GB。"
        case .reached: return "最新记录的可用空间已达或低于阈值。"
        case .invalidRecord: return "暂无法估算，最新记录的时间或容量无效。"
        case .unknownVolume: return "暂无法估算，最新记录缺少磁盘卷标识。"
        case .stale: return "记录已过时，请重新扫描后再估算。"
        case .insufficient: return "暂无法估算，近两周需至少 8 次记录，且覆盖至少 7 天。"
        case .sparse: return "暂无法估算，记录间隔超过 3 天。"
        case .notDeclining: return "可用空间持平或回升，暂无法估算。"
        case .jump: return "近期可用空间出现大幅变化，暂无法估算。"
        case .unstable: return "近期可用空间下降速度不稳定，暂无法估算。"
        case .beyondHorizon: return "按近期速度，两周内预计不会降至阈值。"
        }
    }
}
