//
//  DiskHogApp.swift
//  DiskHog
//
//  Created on 2025-11-17.
//

import SwiftUI
import AppKit

@MainActor
struct AppDependencies {
    let storageService: any SnapshotStoring
    let scanService: DiskScanService
    let chartService: ChartDataService
    
    static func makeDefault() throws -> AppDependencies {
        AppDependencies(
            storageService: try StorageService(),
            scanService: DiskScanService(),
            chartService: ChartDataService()
        )
    }

    static func makePreview() -> AppDependencies {
        AppDependencies(
            storageService: InMemoryStorageService(),
            scanService: DiskScanService(),
            chartService: ChartDataService()
        )
    }
}

@main
struct DiskHogApp: App {
    // MARK: - Properties
    
    @StateObject private var bootstrap: AppBootstrap
    
    // MARK: - Initialization
    
    init() {
        _bootstrap = StateObject(wrappedValue: AppBootstrap())
    }
    
    // MARK: - Body
    
    var body: some Scene {
        MenuBarExtra("DiskHog", systemImage: "externaldrive.fill") {
            if let dependencies = bootstrap.dependencies {
                ContentView(dependencies: dependencies)
            } else {
                StartupErrorView(
                    message: bootstrap.startupErrorMessage ?? "应用初始化失败"
                )
            }
            
            Divider()
            
            Button("退出 DiskHog") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class AppBootstrap: ObservableObject {
    let dependencies: AppDependencies?
    let startupErrorMessage: String?
    let snapshotScheduler: SnapshotScheduler?

    init(
        dependenciesProvider: (@MainActor () throws -> AppDependencies)? = nil,
        shouldStartScheduler: Bool = true,
        isUITesting: Bool = AppEnvironment.isUITesting,
        isUnitTesting: Bool = AppEnvironment.isUnitTesting,
        startsInStatistics: Bool = AppEnvironment.startsInStatistics
    ) {
        do {
            let isTesting = isUITesting || isUnitTesting
            let dependencies: AppDependencies
            if let dependenciesProvider {
                dependencies = try dependenciesProvider()
            } else {
                dependencies = try isTesting ? AppDependencies.makePreview() : AppDependencies.makeDefault()
            }
            let scheduler = isTesting ? nil : SnapshotScheduler(
                storageService: dependencies.storageService,
                scanService: dependencies.scanService
            )

            self.dependencies = dependencies
            self.snapshotScheduler = scheduler
            self.startupErrorMessage = nil

            if shouldStartScheduler, let scheduler {
                DispatchQueue.main.async {
                    scheduler.start()
                }
            }

            if isUITesting && !AppEnvironment.usesMenuBarForUITests {
                NSApplication.shared.setActivationPolicy(.regular)
                let rootView = ContentView(
                    dependencies: dependencies,
                    startInStatistics: startsInStatistics
                )
                DispatchQueue.main.async {
                    UITestingWindowController.shared.show(rootView: rootView)
                }
            }
        } catch {
            Logger.shared.error("应用初始化失败: \(error.localizedDescription)")
            self.dependencies = nil
            self.snapshotScheduler = nil
            self.startupErrorMessage = error.localizedDescription

            if isUITesting && !AppEnvironment.usesMenuBarForUITests {
                NSApplication.shared.setActivationPolicy(.regular)
                let rootView = StartupErrorView(message: error.localizedDescription)
                DispatchQueue.main.async {
                    UITestingWindowController.shared.show(rootView: rootView)
                }
            }
        }
    }
}

private struct StartupErrorView: View {
    let message: String

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 40))
                .foregroundColor(.orange)
                .accessibilityHidden(true)

            Text("DiskHog 无法启动")
                .font(.headline)

            Text(message)
                .font(.callout)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .textSelection(.enabled)

            Text("请检查磁盘空间和应用支持目录权限后重新打开应用。")
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(width: 360)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("startupErrorView")
    }
}

enum AppEnvironment {
    static var usesMenuBarForUITests: Bool {
        ProcessInfo.processInfo.arguments.contains("--ui-testing-menu-bar")
    }

    static var isUnitTesting: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil ||
            NSClassFromString("XCTestCase") != nil
    }

    static var isUITesting: Bool {
        let processInfo = ProcessInfo.processInfo
        return processInfo.arguments.contains("--ui-testing") ||
            processInfo.environment["DISKHOG_UI_TESTING"] == "1"
    }
    
    static var startsInStatistics: Bool {
        let processInfo = ProcessInfo.processInfo
        return processInfo.arguments.contains("--ui-testing-statistics") ||
            processInfo.environment["DISKHOG_START_STATISTICS"] == "1"
    }

    static var usesEmptyStatistics: Bool {
        let processInfo = ProcessInfo.processInfo
        return processInfo.arguments.contains("--ui-testing-empty-statistics") ||
            processInfo.environment["DISKHOG_EMPTY_STATISTICS"] == "1"
    }
}

@MainActor
private final class UITestingWindowController {
    static let shared = UITestingWindowController()
    
    private var window: NSWindow?
    
    private init() {}
    
    func show<RootView: View>(rootView: RootView) {
        guard window == nil else {
            window?.makeKeyAndOrderFront(nil)
            return
        }

        let window = NSWindow(
            contentRect: NSRect(x: 100, y: 100, width: 600, height: 800),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "DiskHog"
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.contentViewController = NSHostingController(
            rootView: rootView
        )
        window.makeKeyAndOrderFront(nil)
        NSApplication.shared.activate(ignoringOtherApps: true)
        self.window = window
    }
}
