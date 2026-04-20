//
//  DiskHogApp.swift
//  DiskHog
//
//  Created on 2025-11-17.
//

import SwiftUI
import AppKit

@main
struct DiskHogApp: App {
    // MARK: - Properties
    
    /// 快照调度器
    @StateObject private var snapshotScheduler: SnapshotScheduler
    
    // MARK: - Initialization
    
    init() {
        // 初始化服务
        let storageService: StorageService
        do {
            storageService = try StorageService()
        } catch {
            fatalError("无法初始化存储服务: \(error.localizedDescription)")
        }
        
        let scanService = DiskScanService()
        
        // 初始化快照调度器
        let scheduler = SnapshotScheduler(
            storageService: storageService,
            scanService: scanService
        )
        
        _snapshotScheduler = StateObject(wrappedValue: scheduler)
        
        if AppEnvironment.isUITesting {
            NSApplication.shared.setActivationPolicy(.regular)
            DispatchQueue.main.async {
                UITestingWindowController.shared.show()
            }
        }
    }
    
    // MARK: - Body
    
    var body: some Scene {
        MenuBarExtra("DiskHog", systemImage: "externaldrive.fill") {
            ContentView()
                .onAppear {
                    // 启动快照调度器
                    snapshotScheduler.start()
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
    
    func show() {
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
            rootView: ContentView(startInStatistics: AppEnvironment.startsInStatistics)
        )
        window.makeKeyAndOrderFront(nil)
        NSApplication.shared.activate(ignoringOtherApps: true)
        self.window = window
    }
}
