//
//  ContentViewModel.swift
//  DiskHog
//
//  Created on 2026-04-20.
//

import Foundation

@MainActor
final class ContentViewModel: ObservableObject {
    enum AppTab {
        case diskUsage
        case statistics
    }
    
    @Published var hasPermission = false
    @Published var showWelcome = false
    @Published var selectedTab: AppTab
    
    private let permissionManager: any PermissionManaging
    private let isUITesting: Bool
    
    init(
        permissionManager: any PermissionManaging = PermissionManager.shared,
        startInStatistics: Bool = false,
        isUITesting: Bool = AppEnvironment.isUITesting
    ) {
        self.permissionManager = permissionManager
        self.isUITesting = isUITesting
        self.selectedTab = startInStatistics ? .statistics : .diskUsage
    }
    
    func handleAppear(startInStatistics: Bool) {
        if startInStatistics {
            selectedTab = .statistics
        }
        refreshPermissionStatus()
    }
    
    func handlePermissionChange(_ newValue: Bool) {
        if newValue {
            showWelcome = false
        }
    }
    
    func selectTab(_ tab: AppTab) {
        selectedTab = tab
    }
    
    func refreshPermissionStatus() {
        if isUITesting {
            hasPermission = true
            showWelcome = false
            return
        }
        
        let hasFullDiskAccess = permissionManager.hasFullDiskAccess()
        hasPermission = hasFullDiskAccess
        
        if permissionManager.isFirstLaunch() {
            showWelcome = true
        } else {
            showWelcome = !hasFullDiskAccess
        }
    }
}
