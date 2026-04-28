//
//  DiskUsageListView.swift
//  DiskHog
//
//  Created on 2025-11-18.
//

import SwiftUI

/// 磁盘占用列表视图，显示文件和目录的磁盘占用情况
struct DiskUsageListView: View {
    
    // MARK: - Properties
    
    /// 磁盘占用 ViewModel
    @StateObject private var viewModel: DiskUsageViewModel
    
    @MainActor
    init() {
        self.init(
            scanService: DiskScanService(),
            storageService: AppDependencies.makeDefault().storageService
        )
    }
    
    init(
        scanService: any DiskScanning,
        storageService: StorageService
    ) {
        _viewModel = StateObject(
            wrappedValue: DiskUsageViewModel(
                scanService: scanService,
                storageService: storageService
            )
        )
    }
    
    // MARK: - Computed Properties
    
    /// 当前显示的项目列表
    private var currentItems: [DiskItem] {
        if let lastItem = viewModel.currentPath.last {
            return lastItem.children ?? []
        }
        return viewModel.rootItems
    }
    
    /// 当前路径的总大小（用于计算百分比）
    private var totalSize: Int64 {
        if let lastItem = viewModel.currentPath.last {
            return lastItem.size
        }
        return viewModel.rootItems.reduce(0) { $0 + $1.size }
    }
    
    // MARK: - Body
    
    var body: some View {
        VStack(spacing: 0) {
            // 导航栏
            navigationBar
            
            Divider()
            
            // 主内容区域
            ZStack {
                if viewModel.isLoading {
                    // 加载指示器
                    loadingView
                } else if let errorMessage = viewModel.errorMessage {
                    // 错误消息
                    errorView(message: errorMessage)
                } else if currentItems.isEmpty {
                    // 空状态
                    emptyView
                } else {
                    // 磁盘项目列表
                    diskItemsList
                }
            }
        }
        .frame(width: 600, height: 800)
        .alert("错误", isPresented: .constant(viewModel.errorMessage != nil && !viewModel.isLoading)) {
            Button("确定") {
                viewModel.errorMessage = nil
            }
            Button("重试") {
                Task {
                    await viewModel.refreshData()
                }
            }
        } message: {
            if let errorMessage = viewModel.errorMessage {
                Text(errorMessage)
            }
        }
        .task {
            // 视图出现时启动扫描
            if viewModel.rootItems.isEmpty {
                if AppEnvironment.isUITesting {
                    viewModel.loadSampleDataForUITests()
                } else {
                    await viewModel.startScan()
                }
            }
        }
    }
    
    // MARK: - View Components
    
    /// 导航栏
    private var navigationBar: some View {
        HStack {
            // 返回按钮
            if !viewModel.currentPath.isEmpty {
                Button(action: {
                    viewModel.navigateBack()
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                        Text("返回")
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("返回上级目录")
                .accessibilityHint("返回到上一级目录")
            }
            
            // 当前路径
            VStack(alignment: .leading, spacing: 2) {
                Text(currentPathTitle)
                    .font(.body)
                    .fontWeight(.semibold)
                
                if !viewModel.currentPath.isEmpty {
                    Text(currentPathSubtitle)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("diskUsageTitle")
            .accessibilityLabel("当前位置：\(currentPathTitle)")
            .accessibilityValue(viewModel.currentPath.isEmpty ? "根目录" : currentPathSubtitle)
            
            Spacer()
            
            // 刷新按钮
            Button(action: {
                Task {
                    await viewModel.refreshData()
                }
            }) {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.plain)
            .disabled(viewModel.isLoading)
            .accessibilityIdentifier("refreshButton")
            .accessibilityLabel("刷新")
            .accessibilityHint("重新扫描当前目录")
        }
        .padding()
    }
    
    /// 磁盘项目列表
    private var diskItemsList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(currentItems.sorted { $0.size > $1.size }) { item in
                    DiskItemRow(
                        item: item,
                        totalSize: totalSize,
                        onNavigate: { item in
                            viewModel.navigateToItem(item)
                        }
                    )
                    .padding(.horizontal)
                    .padding(.vertical, 4)
                    
                    if item.id != currentItems.last?.id {
                        Divider()
                            .padding(.leading, 48)
                    }
                }
            }
        }
        .refreshable {
            await viewModel.refreshData()
        }
    }
    
    /// 加载视图
    private var loadingView: some View {
        VStack(spacing: 16) {
            ProgressView()
                .scaleEffect(1.5)
                .accessibilityLabel("正在加载")
            
            Text("正在扫描磁盘...")
                .font(.body)
                .fontWeight(.medium)
            
            if viewModel.scanProgress > 0 {
                ProgressView(value: viewModel.scanProgress)
                    .frame(width: 200)
                    .accessibilityLabel("扫描进度")
                    .accessibilityValue("\(Int(viewModel.scanProgress * 100))%")
                
                Text("\(Int(viewModel.scanProgress * 100))%")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("正在扫描磁盘")
        .accessibilityValue(viewModel.scanProgress > 0 ? "进度 \(Int(viewModel.scanProgress * 100))%" : "准备中")
    }
    
    /// 错误视图
    private func errorView(message: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 48))
                .foregroundColor(.orange)
                .accessibilityLabel("错误图标")
            
            Text("出错了")
                .font(.body)
                .fontWeight(.semibold)
            
            Text(message)
                .font(.body)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            
            Button("重试") {
                Task {
                    await viewModel.refreshData()
                }
            }
            .buttonStyle(.borderedProminent)
            .accessibilityLabel("重试")
            .accessibilityHint("重新扫描磁盘")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("错误：\(message)")
    }
    
    /// 空状态视图
    private var emptyView: some View {
        VStack(spacing: 16) {
            Image(systemName: "folder")
                .font(.system(size: 48))
                .foregroundColor(.secondary)
                .accessibilityLabel("空文件夹图标")
            
            Text("此目录为空")
                .font(.body)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("此目录为空")
    }
    
    // MARK: - Helper Properties
    
    /// 当前路径标题
    private var currentPathTitle: String {
        if let lastItem = viewModel.currentPath.last {
            return lastItem.name
        }
        return "磁盘占用"
    }
    
    /// 当前路径副标题
    private var currentPathSubtitle: String {
        if let lastItem = viewModel.currentPath.last {
            return lastItem.path.path
        }
        return ""
    }
}

// MARK: - Preview

#Preview {
    DiskUsageListView()
}
