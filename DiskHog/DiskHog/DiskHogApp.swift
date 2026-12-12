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
    var capacity = VolumeCapacityMonitor()
    var recordingService: SnapshotScheduler? = nil
    
    static func makeDefault() throws -> AppDependencies {
        let storage = try StorageService()
        let scanner = DiskScanService(measurement: .allocated, ignoreVanishedFiles: true)
        let recording = SnapshotScheduler(storageService: storage, scanService: scanner,
            captureService: UsageCaptureService(scanner: scanner), defaults: .standard, observesActivity: true,
            settings: RecordingSettings(manager: SystemLoginItemManager()))
        return AppDependencies(storageService: storage, scanService: scanner, chartService: ChartDataService(), recordingService: recording)
    }

    static func makePreview() -> AppDependencies {
        let storage = InMemoryStorageService()
        let scanner = DiskScanService()
        let growth = ProcessInfo.processInfo.arguments.contains("--ui-testing-growth")
        if growth && !AppEnvironment.usesEmptyStatistics { GrowthSampleData.seed(storage) }
        let recording: SnapshotScheduler?
        if growth && ProcessInfo.processInfo.arguments.contains("--ui-testing-partial-scan") {
            recording = GrowthSampleData.makePartialScan(storage: storage)
            recording?.scanNow()
        } else {
            recording = growth ? SnapshotScheduler(storageService: storage, scanService: scanner) : nil
        }
        if let recording { Task { await recording.reloadHistory() } }
        var free: Int64 = 200_000_000_000
        let capacity = VolumeCapacityMonitor {
            free = free >= 250_000_000_000 ? 200_000_000_000 : free + 1_000_000_000
            return VolumeCapacity(volumeID: "demo", total: 512_000_000_000, free: free,
                                  important: free + 30_000_000_000, measuredAt: Date())
        }
        return AppDependencies(storageService: storage, scanService: scanner, chartService: ChartDataService(), capacity: capacity, recordingService: recording)
    }
}

@main
struct DiskHogApp: App {
    // MARK: - Properties
    
    @StateObject private var bootstrap: AppBootstrap
    @StateObject private var updateService = UpdateService()
    
    // MARK: - Initialization
    
    init() {
        // StateObject's autoclosure is lazy. MenuBarExtra content may not mount at login,
        // so create bootstrap eagerly before handing its lifetime to SwiftUI.
        let bootstrap = AppBootstrap()
        _bootstrap = StateObject(wrappedValue: bootstrap)
    }
    
    // MARK: - Body
    
    var body: some Scene {
        MenuBarExtra("DiskHog", systemImage: "externaldrive.fill") {
            VStack(alignment: .leading, spacing: 0) {
                if let dependencies = bootstrap.dependencies {
                    if let recording = dependencies.recordingService {
                        MenuRecordingSummary(recording: recording, capacity: dependencies.capacity)
                    } else {
                        ContentView(dependencies: dependencies)
                    }
                } else {
                    StartupErrorView(
                        message: bootstrap.startupErrorMessage ?? "应用初始化失败"
                    )
                }

                Divider()
                    .padding(.horizontal, 12)
                UpdateControls(service: updateService)
                Divider()
                    .padding(.horizontal, 12)

                Button {
                    NSApplication.shared.terminate(nil)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "power")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                            .frame(width: 18, alignment: .center)
                            .accessibilityHidden(true)
                        Text("退出 DiskHog")
                        Spacer()
                        Text("⌘Q")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                }
                .buttonStyle(MenuBarRowButtonStyle())
                .keyboardShortcut("q")
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
            }
        }
        .menuBarExtraStyle(.window)
        Window("DiskHog 空间变化", id: "analysis") {
            if let dependencies = bootstrap.dependencies {
                ContentView(dependencies: dependencies)
            }
        }
        .defaultSize(width: 960, height: 820)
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
            let scheduler = isTesting ? nil : (dependencies.recordingService ?? SnapshotScheduler(
                storageService: dependencies.storageService,
                scanService: dependencies.scanService
            ))

            self.dependencies = dependencies
            self.snapshotScheduler = scheduler
            self.startupErrorMessage = nil

            if shouldStartScheduler, let scheduler {
                DispatchQueue.main.async {
                    scheduler.start(createImmediately: true)
                }
            }

            if (isUITesting && !AppEnvironment.usesMenuBarForUITests) ||
                (!isTesting && ProcessInfo.processInfo.arguments.contains("--open-analysis")) {
                if isUITesting { NSApplication.shared.setActivationPolicy(.regular) }
                let rootView = ContentView(
                    dependencies: dependencies,
                    startInStatistics: startsInStatistics
                )
                DispatchQueue.main.async {
                    AppWindowController.shared.show(rootView: rootView)
                }
            }
        } catch {
            Logger.shared.error("应用初始化失败: \(error.localizedDescription)")
            self.dependencies = nil
            self.snapshotScheduler = nil
            self.startupErrorMessage = error.localizedDescription

            if (isUITesting && !AppEnvironment.usesMenuBarForUITests) ||
                (!isUITesting && !isUnitTesting && ProcessInfo.processInfo.arguments.contains("--open-analysis")) {
                if isUITesting { NSApplication.shared.setActivationPolicy(.regular) }
                let rootView = StartupErrorView(message: error.localizedDescription)
                DispatchQueue.main.async {
                    AppWindowController.shared.show(rootView: rootView)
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
private final class AppWindowController {
    static let shared = AppWindowController()
    
    private var window: NSWindow?
    
    private init() {}
    
    func show<RootView: View>(rootView: RootView) {
        guard window == nil else {
            window?.makeKeyAndOrderFront(nil)
            return
        }

        let window = NSWindow(
            contentRect: NSRect(x: 100, y: 100,
                                width: ProcessInfo.processInfo.arguments.contains("--ui-testing-growth") ? 960 : 600,
                                height: 760),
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
        if ProcessInfo.processInfo.arguments.contains("--ui-testing-growth") ||
            ProcessInfo.processInfo.arguments.contains("--open-analysis") {
            let narrow = AppEnvironment.isUITesting && ProcessInfo.processInfo.arguments.contains("--ui-testing-minimum-width")
            window.setContentSize(NSSize(width: narrow ? 780 : 960, height: 760))
        }
        window.makeKeyAndOrderFront(nil)
        NSApplication.shared.activate(ignoringOtherApps: true)
        self.window = window
    }
}
