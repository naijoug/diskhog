import XCTest
import Combine
@testable import DiskHog

@MainActor
final class UpdateServiceTests: XCTestCase {
    private let validInfo: [String: Any] = [
        "SUFeedURL": "https://github.com/naijoug/diskhog/releases/latest/download/appcast.xml",
        "SUPublicEDKey": Data(repeating: 1, count: 32).base64EncodedString()
    ]

    private final class Driver: UpdateDriving {
        let ready = CurrentValueSubject<Bool, Never>(true)
        let automatic = CurrentValueSubject<Bool, Never>(true)
        let version = CurrentValueSubject<String?, Never>(nil)
        var canCheck: AnyPublisher<Bool, Never> { ready.eraseToAnyPublisher() }
        var automaticChecks: AnyPublisher<Bool, Never> { automatic.eraseToAnyPublisher() }
        var availableVersion: AnyPublisher<String?, Never> { version.eraseToAnyPublisher() }
        var starts = 0
        var checks = 0
        var failStart = false
        func start() throws {
            starts += 1
            if failStart { throw NSError(domain: "test", code: 1) }
        }
        func check() { checks += 1 }
        func setAutomaticChecks(_ enabled: Bool) { automatic.send(enabled) }
    }

    func testInvalidFeedOrKeyDoesNotCreateUpdater() {
        for invalid in [
            [String: Any](),
            ["SUFeedURL": "http://example.com/appcast.xml", "SUPublicEDKey": validInfo["SUPublicEDKey"]!],
            ["SUFeedURL": "https://user:password@example.com/feed", "SUPublicEDKey": validInfo["SUPublicEDKey"]!],
            ["SUFeedURL": validInfo["SUFeedURL"]!, "SUPublicEDKey": "invalid"]
        ] {
            let service = UpdateService(info: invalid, isTesting: false) {
                XCTFail("Invalid configuration must never start network activity")
                return Driver()
            }
            XCTAssertFalse(service.canCheckForUpdates)
            XCTAssertNotNil(service.unavailableReason)
        }
    }

    func testTestModeDoesNotCreateUpdaterEvenWithValidConfiguration() {
        let service = UpdateService(info: validInfo, isTesting: true) {
            XCTFail("Test startup must remain isolated")
            return Driver()
        }
        service.checkForUpdates()
        XCTAssertFalse(service.canCheckForUpdates)
        XCTAssertNotNil(service.unavailableReason)
    }

    func testChecksFollowDriverReadinessAndObserveUserPreference() {
        let driver = Driver()
        let service = UpdateService(info: validInfo, isTesting: false) { driver }
        XCTAssertEqual(driver.starts, 1)
        XCTAssertTrue(service.canCheckForUpdates)
        service.checkForUpdates()
        driver.ready.send(false)
        service.checkForUpdates()
        XCTAssertEqual(driver.checks, 1)
        XCTAssertFalse(service.canCheckForUpdates)
        service.setAutomaticChecks(false)
        XCTAssertFalse(service.automaticallyChecksForUpdates)
        driver.version.send("1.2.0")
        XCTAssertEqual(service.availableVersion, "1.2.0")
        driver.version.send(nil)
        XCTAssertNil(service.availableVersion)
    }

    func testStartupFailureDisablesControlsWithoutCrashingApp() {
        let driver = Driver()
        driver.failStart = true
        let service = UpdateService(info: validInfo, isTesting: false) { driver }
        service.checkForUpdates()
        service.setAutomaticChecks(false)
        XCTAssertFalse(service.canCheckForUpdates)
        XCTAssertNotNil(service.unavailableReason)
        XCTAssertEqual(driver.checks, 0)
        XCTAssertTrue(driver.automatic.value)
    }

    func testShippingConfigurationRequiresSignedFeedAndUserConfirmedInstall() {
        let info = Bundle.main.infoDictionary ?? [:]
        XCTAssertNotNil(UpdateConfiguration(info: info))
        XCTAssertEqual(info["SURequireSignedFeed"] as? Bool, true)
        XCTAssertEqual(info["SUAllowsAutomaticUpdates"] as? Bool, false)
        XCTAssertEqual(info["SUEnableSystemProfiling"] as? Bool, false)

        let build = info["CFBundleVersion"] as? String ?? ""
        XCTAssertEqual(build.count, 10, "CFBundleVersion should be a 10-digit YYMMDDHHmm timestamp (got: \(build))")
        XCTAssertTrue(build.allSatisfy(\.isNumber) && build.first != "0")
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyMMddHHmm"
        XCTAssertNotNil(formatter.date(from: build), "CFBundleVersion must parse as YYMMDDHHmm (got: \(build))")
    }
}
