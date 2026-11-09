//
//  ContentView.swift
//  DiskHog
//
//  Created on 2025-11-17.
//

import SwiftUI
import AppKit
import Combine

struct ContentView: View {
    @StateObject private var viewModel: ContentViewModel
    private let dependencies: AppDependencies
    
    @MainActor
    init(startInStatistics: Bool = AppEnvironment.startsInStatistics) {
        self.init(
            dependencies: AppDependencies.makePreview(),
            startInStatistics: startInStatistics
        )
    }
    
    init(
        dependencies: AppDependencies,
        startInStatistics: Bool = AppEnvironment.startsInStatistics
    ) {
        self.dependencies = dependencies
        _viewModel = StateObject(
            wrappedValue: ContentViewModel(startInStatistics: startInStatistics)
        )
    }
    
    var body: some View {
        Group {
            if viewModel.showWelcome && !viewModel.hasPermission {
                WelcomeView(hasPermission: $viewModel.hasPermission)
            } else {
                mainContent
            }
        }
        .onAppear {
            viewModel.handleAppear(startInStatistics: AppEnvironment.startsInStatistics)
        }
        .onChange(of: viewModel.hasPermission) { newValue in
            viewModel.handlePermissionChange(newValue)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            viewModel.refreshPermissionStatus()
        }
    }
    
    @ViewBuilder private var mainContent: some View {
        if let recording = dependencies.recordingService {
            GrowthWorkspace(recording: recording)
                .onAppear { if !AppEnvironment.isUITesting { recording.checkNow() } }
                .onChange(of: viewModel.hasPermission) { hasPermission in
                    if hasPermission && !AppEnvironment.isUITesting { recording.checkNow() }
                }
        } else {
            legacyMainContent
        }
    }

    private var legacyMainContent: some View {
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
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("appHeader")
            .padding()
            .background(Color(nsColor: .controlBackgroundColor))
            
            Divider()
            
            HStack(spacing: 8) {
                Button {
                    viewModel.selectTab(.diskUsage)
                } label: {
                    Label("磁盘占用", systemImage: "externaldrive.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("diskUsageTab")
                
                Button {
                    viewModel.selectTab(.statistics)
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
                switch viewModel.selectedTab {
                case .diskUsage:
                    DiskUsageListView(
                        scanService: dependencies.scanService,
                        storageService: dependencies.storageService
                    )
                case .statistics:
                    StatisticsView(
                        storageService: dependencies.storageService,
                        chartService: dependencies.chartService
                    )
                }
            }
        }
        .frame(width: 600, height: min(700, max(350, (NSScreen.main?.visibleFrame.height ?? 900) - 220)))
    }
}

#Preview {
    ContentView()
}
