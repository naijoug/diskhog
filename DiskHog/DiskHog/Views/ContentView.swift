//
//  ContentView.swift
//  DiskHog
//
//  Created on 2025-11-17.
//

import SwiftUI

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
                
                VStack(alignment: .leading, spacing: 2) {
                    Text("DiskHog")
                        .font(.headline)
                        .fontWeight(.bold)
                    
                    Text("Find what's hogging your disk")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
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
                
                StatisticsView()
                    .tabItem {
                        Label("统计", systemImage: "chart.line.uptrend.xyaxis")
                    }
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
}

#Preview {
    ContentView()
}
