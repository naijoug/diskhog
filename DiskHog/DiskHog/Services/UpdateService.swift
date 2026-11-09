import AppKit
import Combine
import Sparkle

struct UpdateConfiguration {
    let feedURL: URL
    let publicKey: String

    init?(info: [String: Any]) {
        guard let feed = info["SUFeedURL"] as? String,
              let url = URL(string: feed), url.scheme == "https",
              let host = url.host, !host.isEmpty,
              url.user == nil, url.password == nil,
              let key = info["SUPublicEDKey"] as? String,
              Data(base64Encoded: key)?.count == 32 else { return nil }
        feedURL = url
        publicKey = key
    }
}

@MainActor
protocol UpdateDriving: AnyObject {
    var canCheck: AnyPublisher<Bool, Never> { get }
    var automaticChecks: AnyPublisher<Bool, Never> { get }
    var availableVersion: AnyPublisher<String?, Never> { get }
    func start() throws
    func check()
    func setAutomaticChecks(_ enabled: Bool)
}

/// One updater per app lifetime. Tests, previews and unconfigured builds never start it.
@MainActor
final class UpdateService: ObservableObject {
    @Published private(set) var canCheckForUpdates = false
    @Published private(set) var automaticallyChecksForUpdates = false
    @Published private(set) var availableVersion: String?
    @Published private(set) var unavailableReason: String?
    private var driver: (any UpdateDriving)?
    private var subscriptions = Set<AnyCancellable>()

    init(
        info: [String: Any] = Bundle.main.infoDictionary ?? [:],
        isTesting: Bool = AppEnvironment.isUITesting || AppEnvironment.isUnitTesting ||
            ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1",
        makeDriver: @MainActor () -> any UpdateDriving = { SparkleUpdateDriver() }
    ) {
        guard !isTesting else {
            unavailableReason = "测试模式不检查更新"
            return
        }
        guard UpdateConfiguration(info: info) != nil else {
            unavailableReason = "此构建未配置更新，请安装正式发行版"
            return
        }
        let driver = makeDriver()
        do {
            try driver.start()
            self.driver = driver
            driver.canCheck.sink { [weak self] in self?.canCheckForUpdates = $0 }.store(in: &subscriptions)
            driver.automaticChecks.sink { [weak self] in self?.automaticallyChecksForUpdates = $0 }.store(in: &subscriptions)
            driver.availableVersion.sink { [weak self] in self?.availableVersion = $0 }.store(in: &subscriptions)
        } catch {
            unavailableReason = "更新服务暂不可用，请重新打开应用"
            Logger.shared.error("更新服务启动失败: \(error.localizedDescription)")
        }
    }

    func checkForUpdates() {
        guard canCheckForUpdates else { return }
        driver?.check()
    }

    func setAutomaticChecks(_ enabled: Bool) {
        driver?.setAutomaticChecks(enabled)
    }
}

@MainActor
private final class SparkleUpdateDriver: NSObject, UpdateDriving, SPUStandardUserDriverDelegate {
    private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: false, updaterDelegate: nil, userDriverDelegate: self
    )
    private let version = CurrentValueSubject<String?, Never>(nil)

    var canCheck: AnyPublisher<Bool, Never> {
        controller.updater.publisher(for: \.canCheckForUpdates).eraseToAnyPublisher()
    }
    var automaticChecks: AnyPublisher<Bool, Never> {
        controller.updater.publisher(for: \.automaticallyChecksForUpdates).eraseToAnyPublisher()
    }
    var availableVersion: AnyPublisher<String?, Never> { version.eraseToAnyPublisher() }

    func start() throws { try controller.updater.start() }
    func check() {
        NSApplication.shared.activate(ignoringOtherApps: true)
        controller.checkForUpdates(nil)
    }
    func setAutomaticChecks(_ enabled: Bool) {
        controller.updater.automaticallyChecksForUpdates = enabled
    }

    // A menu-bar utility has no Dock icon: keep scheduled updates visible in its
    // own menu, without stealing focus. Clicking the reminder opens Sparkle UI.
    nonisolated var supportsGentleScheduledUpdateReminders: Bool { true }
    nonisolated func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool
    ) -> Bool { false }

    nonisolated func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState
    ) {
        let displayVersion = update.displayVersionString
        Task { @MainActor [weak self] in self?.version.send(displayVersion) }
    }
    nonisolated func standardUserDriverWillFinishUpdateSession() {
        Task { @MainActor [weak self] in self?.version.send(nil) }
    }
}
