import SwiftUI

struct GrowthWatchButton: View {
    @EnvironmentObject private var alerts: GrowthAlerts
    let target: GrowthWatch.Target
    let name: String
    @State private var editing = false

    var body: some View {
        let active = alerts.watches.contains { $0.target == target }
        Button {
            editing = true
        } label: {
            Image(systemName: active ? "bell.fill" : "bell")
                .foregroundStyle(active ? Color.accentColor : Color.secondary)
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(active ? "编辑增长提醒" : "设置增长提醒")
        .accessibilityLabel("\(name) 增长提醒")
        .accessibilityIdentifier("watch." + target.id)
        .popover(isPresented: $editing) {
            GrowthWatchEditor(alerts: alerts, target: target, name: name)
        }
    }
}

private struct GrowthWatchEditor: View {
    @ObservedObject var alerts: GrowthAlerts
    let target: GrowthWatch.Target
    let name: String
    @Environment(\.dismiss) private var dismiss
    @State private var amount = ""

    var body: some View {
        let existing = alerts.watches.first { $0.target == target }
        let threshold = Int64(amount) ?? 0
        VStack(alignment: .leading, spacing: 12) {
            Text(name).font(.headline).lineLimit(2).truncationMode(.middle)
            if case .directory(let path) = target {
                Text(path).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
            }
            Text("相邻两次自动记录的净增长达到以下数值时提醒")
                .font(.callout)
            HStack {
                TextField("正整数", text: $amount)
                    .accessibilityIdentifier("watchThreshold")
                Text("MB")
                if GrowthWatch.thresholdRange.contains(threshold) {
                    Text("约 " + growthBytes(threshold * 1_000_000)).foregroundStyle(.secondary)
                }
            }
            HStack {
                if existing != nil {
                    Button("取消提醒") {
                        alerts.remove(target)
                        dismiss()
                    }
                }
                Spacer()
                Button("保存") {
                    alerts.save(target: target, name: name, thresholdMB: threshold)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!GrowthWatch.thresholdRange.contains(threshold))
                .accessibilityIdentifier("saveGrowthWatch")
            }
        }
        .padding(16)
        .frame(width: 328)
        .onAppear { amount = String(existing?.thresholdMB ?? 2000) }
    }
}

struct GrowthAlertInbox: View {
    @ObservedObject var alerts: GrowthAlerts
    @State private var showing = false

    var body: some View {
        Button {
            showing = true
            alerts.markRead()
        } label: {
            Image(systemName: alerts.unreadCount > 0 ? "bell.badge.fill" : "bell")
                .foregroundStyle(alerts.unreadCount > 0 ? Color.orange : Color.secondary)
                .frame(width: 26, height: 26)
        }
        .buttonStyle(.plain)
        .help("管理增长提醒")
        .accessibilityLabel("管理增长提醒")
        .accessibilityIdentifier("growthInbox")
        .popover(isPresented: $showing) {
            VStack(alignment: .leading, spacing: 10) {
                Text("增长提醒").font(.headline)
                if alerts.watches.isEmpty {
                    Text("在应用详情或目录行点击铃铛，设置自动记录之间的增长阈值。")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(alerts.watches) { watch in
                                Divider()
                                HStack {
                                    Text(watch.name).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                                    Spacer()
                                    Text("≥ " + growthBytes(watch.thresholdMB * 1_000_000))
                                    GrowthWatchButton(target: watch.target, name: watch.name)
                                        .environmentObject(alerts)
                                }
                                if case .directory(let path) = watch.target {
                                    Text(path).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                                }
                                if let hit = watch.lastHit {
                                    Text("最近一次  \(growthDelta(hit.bytes))").foregroundStyle(.orange)
                                    Text("\(hit.start.formatted(date: .abbreviated, time: .shortened)) → \(hit.end.formatted(date: .abbreviated, time: .shortened))")
                                        .font(.caption)
                                }
                            }
                        }
                    }
                    .frame(height: min(320, CGFloat(alerts.watches.count) * 116))
                }
                if alerts.supportsNotifications {
                    Divider()
                    Toggle("同时发送 macOS 通知", isOn: Binding(
                        get: { alerts.notificationsEnabled },
                        set: { enabled in Task { await alerts.setNotifications(enabled) } }
                    ))
                    if let message = alerts.notificationError {
                        Text(message).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(16)
            .frame(width: 356)
        }
    }
}

struct MenuGrowthAlerts: View {
    @ObservedObject var alerts: GrowthAlerts

    var body: some View {
        if alerts.unreadCount > 0 {
            Label("有 \(alerts.unreadCount) 条增长提醒，打开空间分析查看", systemImage: "bell.badge.fill")
                .font(.callout)
                .foregroundStyle(.orange)
        }
    }
}
