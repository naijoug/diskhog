import Foundation
import ServiceManagement

@MainActor
protocol LoginItemManaging {
    var isEnabled: Bool { get }
    var needsApproval: Bool { get }
    func setEnabled(_ enabled: Bool) throws
}

@MainActor
struct SystemLoginItemManager: LoginItemManaging {
    var isEnabled: Bool { SMAppService.mainApp.status == .enabled }
    var needsApproval: Bool { SMAppService.mainApp.status == .requiresApproval }
    func setEnabled(_ enabled: Bool) throws {
        if enabled { try SMAppService.mainApp.register() }
        else { try SMAppService.mainApp.unregister() }
    }
}

@MainActor
final class RecordingSettings: ObservableObject {
    @Published private(set) var loginEnabled = false
    @Published private(set) var needsApproval = false
    @Published var error: String?
    private let manager: (any LoginItemManaging)?

    init(manager: (any LoginItemManaging)? = nil) {
        self.manager = manager
        refresh()
    }
    func refresh() {
        loginEnabled = manager?.isEnabled ?? false
        needsApproval = manager?.needsApproval ?? false
    }
    func setLoginEnabled(_ enabled: Bool) {
        guard let manager else { return }
        do {
            try manager.setEnabled(enabled)
            error = nil
        } catch {
            self.error = "无法更改登录启动：\(error.localizedDescription)"
        }
        refresh()
    }
    func openLoginSettings() {
        guard manager != nil else { return }
        SMAppService.openSystemSettingsLoginItems()
    }
}
