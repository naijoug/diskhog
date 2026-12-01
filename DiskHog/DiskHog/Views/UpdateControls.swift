import SwiftUI
import AppKit

struct MenuBarRowButtonStyle: ButtonStyle {
    var prominent: Bool = false
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: prominent ? .medium : .regular))
            .foregroundStyle(
                !isEnabled ? Color.secondary.opacity(0.55) :
                (prominent ? Color.accentColor : Color.primary)
            )
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(backgroundColor(isPressed: configuration.isPressed))
            )
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .onHover { hovering in
                isHovered = hovering
            }
    }

    private func backgroundColor(isPressed: Bool) -> Color {
        guard isEnabled else { return .clear }
        if isPressed {
            return prominent ? Color.accentColor.opacity(0.22) : Color.primary.opacity(0.12)
        }
        if isHovered {
            return prominent ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.07)
        }
        return prominent ? Color.accentColor.opacity(0.08) : .clear
    }
}

struct UpdateControls: View {
    @ObservedObject var service: UpdateService
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .frame(width: 18, alignment: .center)
                    .accessibilityHidden(true)
                Text("自动检查更新")
                    .font(.system(size: 13))
                    .foregroundStyle(service.unavailableReason == nil ? .primary : .secondary)
                Spacer()
                Toggle("自动检查更新", isOn: Binding(
                    get: { service.automaticallyChecksForUpdates },
                    set: { service.setAutomaticChecks($0) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .disabled(service.unavailableReason != nil)
                .accessibilityIdentifier("automaticUpdatesToggle")
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)

            Button {
                dismiss()
                NSApplication.shared.activate(ignoringOtherApps: true)
                service.checkForUpdates()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 13))
                        .foregroundStyle(
                            !service.canCheckForUpdates ? Color.secondary.opacity(0.55) :
                            (service.availableVersion != nil ? Color.accentColor : Color.secondary)
                        )
                        .frame(width: 18, alignment: .center)
                        .accessibilityHidden(true)
                    Text(service.availableVersion.map { "发现新版本 \($0)…" } ?? "检查更新…")
                    Spacer()
                    if service.availableVersion != nil {
                        Circle()
                            .fill(Color.accentColor)
                            .frame(width: 6, height: 6)
                            .accessibilityHidden(true)
                    }
                }
            }
            .buttonStyle(MenuBarRowButtonStyle(prominent: service.availableVersion != nil))
            .disabled(!service.canCheckForUpdates)
            .accessibilityIdentifier("checkForUpdatesButton")

            if let reason = service.unavailableReason {
                Text(reason)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
    }
}
