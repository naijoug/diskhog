//
//  ContentView.swift
//  DiskHog
//
//  Created on 2025-11-17.
//

import SwiftUI
import AppKit

struct ContentView: View {
    @State private var hasPermission = false
    @State private var showWelcome = false
    
    var body: some View {
        Group {
            if showWelcome && !hasPermission {
                WelcomeView(hasPermission: $hasPermission)
            } else {
                mainContent
            }
        }
        .onAppear {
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
            .padding()
            .background(Color(nsColor: .controlBackgroundColor))
            
            Divider()
            
            // 主内容区域 - TabView
            TabView {
                DiskUsageListView()
                    .tabItem {
                        Label("磁盘占用", systemImage: "externaldrive.fill")
                    }
                    .accessibilityLabel("磁盘占用标签页")
                    .accessibilityHint("显示文件和目录的磁盘占用情况")
                
                StatisticsView()
                    .tabItem {
                        Label("统计", systemImage: "chart.line.uptrend.xyaxis")
                    }
                    .accessibilityLabel("统计标签页")
                    .accessibilityHint("显示磁盘占用的历史趋势图表")
            }
        }
        .frame(width: 600, height: 800)
    }
    
    /// 检查权限状态
    private func checkPermissionStatus() {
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
