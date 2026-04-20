//
//  ContentView.swift
//  DiskHog
//
//  Created on 2025-11-17.
//

import SwiftUI
import AppKit

struct ContentView: View {
    private enum AppTab {
        case diskUsage
        case statistics
    }
    
    @State private var hasPermission = false
    @State private var showWelcome = false
    @State private var selectedTab: AppTab
    
    init(startInStatistics: Bool = AppEnvironment.startsInStatistics) {
        _selectedTab = State(initialValue: startInStatistics ? .statistics : .diskUsage)
    }
    
    var body: some View {
        Group {
            if showWelcome && !hasPermission {
                WelcomeView(hasPermission: $hasPermission)
            } else {
                mainContent
            }
        }
        .onAppear {
            if AppEnvironment.startsInStatistics {
                selectedTab = .statistics
            }
            checkPermissionStatus()
            setupNotificationObserver()
        }
        .onChange(of: hasPermission) { newValue in
            if newValue {
                showWelcome = false
            }
        }
    }
    
    private var mainContent: some View {
        VStack(spacing: 0) {
            // 应用标语头部
            HStack {
                Image(systemName: "externaldrive.fill")
                    .font(.title2)
                    .foregroundColor(.blue)
                    .accessibilityLabel("DiskHog 应用图标")
                
                VStack(alignment: .leading, spacing: 2) {
                    Text("DiskHog")
                        .font(.headline)
                        .fontWeight(.bold)
                    
                    Text("Find what's hogging your disk")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("DiskHog，查找占用磁盘空间的文件")
                
                Spacer()
            }
            .accessibilityIdentifier("appHeader")
            .padding()
            .background(Color(nsColor: .controlBackgroundColor))
            
            Divider()
            
            HStack(spacing: 8) {
                Button {
                    selectedTab = .diskUsage
                } label: {
                    Label("磁盘占用", systemImage: "externaldrive.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("diskUsageTab")
                
                Button {
                    selectedTab = .statistics
                } label: {
                    Label("统计", systemImage: "chart.line.uptrend.xyaxis")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("statisticsTab")
            }
            .padding()
            
            Divider()
            
            Group {
                switch selectedTab {
                case .diskUsage:
                    DiskUsageListView()
                        .accessibilityIdentifier("diskUsageTabContent")
                        .accessibilityLabel("磁盘占用标签页")
                        .accessibilityHint("显示文件和目录的磁盘占用情况")
                case .statistics:
                    StatisticsView()
                        .accessibilityIdentifier("statisticsTabContent")
                        .accessibilityLabel("统计标签页")
                        .accessibilityHint("显示磁盘占用的历史趋势图表")
                }
            }
        }
        .frame(width: 600, height: 800)
    }
    
    /// 检查权限状态
    private func checkPermissionStatus() {
        if AppEnvironment.isUITesting {
            hasPermission = true
            showWelcome = false
            return
        }
        
        let permissionManager = PermissionManager.shared
        
        // 检查是否是首次启动或没有权限
        if permissionManager.isFirstLaunch() {
            showWelcome = true
            hasPermission = permissionManager.hasFullDiskAccess()
        } else {
            hasPermission = permissionManager.hasFullDiskAccess()
            showWelcome = !hasPermission
        }
    }
    
    /// 设置通知观察者，监听应用激活事件
    private func setupNotificationObserver() {
        NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { _ in
            // 当应用重新激活时，重新检查权限状态
            checkPermissionStatus()
        }
    }
}

#Preview {
    ContentView()
}
