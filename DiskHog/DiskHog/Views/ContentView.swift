//
//  ContentView.swift
//  DiskHog
//
//  Created on 2025-11-17.
//

import SwiftUI

struct ContentView: View {
    var body: some View {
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
}

#Preview {
    ContentView()
}
