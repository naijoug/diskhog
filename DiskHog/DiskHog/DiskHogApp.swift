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
    let storageService: StorageService
    let scanService: DiskScanService
    let chartService: ChartDataService
    
    static func makeDefault() -> AppDependencies {
        do {
            return AppDependencies(
                storageService: try StorageService(),
                scanService: DiskScanService(),
                chartService: ChartDataService()
            )
        } catch {
            fatalError("无法初始化应用依赖: \(error.localizedDescription)")
        }
    }
}

@main
struct DiskHogApp: App {
    // MARK: - Properties
    
    private let dependencies: AppDependencies
    
    /// 快照调度器
    @StateObject private var snapshotScheduler: SnapshotScheduler
    
    // MARK: - Initialization
    
    init() {
        let dependencies = AppDependencies.makeDefault()
        self.dependencies = dependencies
        
        // 初始化快照调度器
        let scheduler = SnapshotScheduler(
            storageService: dependencies.storageService,
            scanService: dependencies.scanService
        )
        
        _snapshotScheduler = StateObject(wrappedValue: scheduler)
        
        DispatchQueue.main.async {
            scheduler.start()
        }
        
        if AppEnvironment.isUITesting {
            NSApplication.shared.setActivationPolicy(.regular)
            let rootView = ContentView(
                dependencies: dependencies,
                startInStatistics: AppEnvironment.startsInStatistics
            )
            DispatchQueue.main.async {
                UITestingWindowController.shared.show(rootView: rootView)
            }
        }
    }
    
    // MARK: - Body
    
    var body: some Scene {
        MenuBarExtra("DiskHog", systemImage: "externaldrive.fill") {
            ContentView(dependencies: dependencies)
            
            Divider()
            
            Button("退出 DiskHog") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }
        .menuBarExtraStyle(.window)
    }
}

enum AppEnvironment {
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
}

@MainActor
private final class UITestingWindowController {
    static let shared = UITestingWindowController()
    
    private var window: NSWindow?
    
    private init() {}
    
    func show(rootView: ContentView) {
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
