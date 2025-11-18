//
//  DiskHogApp.swift
//  DiskHog
//
//  Created on 2025-11-17.
//

import SwiftUI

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
    }
    
    // MARK: - Body
    
    var body: some Scene {
        MenuBarExtra("DiskHog", systemImage: "externaldrive.fill") {
            ContentView()
                .onAppear {
                    // 启动快照调度器
                    snapshotScheduler.start()
                }
        }
        .menuBarExtraStyle(.window)
    }
}
