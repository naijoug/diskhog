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
            storageService: AppDependencies.makePreview().storageService
        )
    }

    init(
        scanService: any DiskScanning,
        storageService: any SnapshotStoring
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

            if let warningMessage = viewModel.warningMessage {
                warningBanner(message: warningMessage)
            }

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
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .alert("错误", isPresented: .constant(viewModel.errorMessage != nil && !viewModel.isLoading)) {
            Button("确定") {
                viewModel.errorMessage = nil
            }
            Button("重试") {
                Task {
                    await refreshDisplayedData()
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
                    viewModel.startScanTask()
                }
            }
        }
        .onDisappear {
            viewModel.cancelScan()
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
                    Label("返回", systemImage: "chevron.left")
                }
                .buttonStyle(.bordered)
                .disabled(viewModel.isLoading)
                .accessibilityIdentifier("backButton")
                .accessibilityLabel("返回上级目录")
                .accessibilityHint("返回到上一级目录")
            }

            // 当前路径
            VStack(alignment: .leading, spacing: 2) {
                Text(currentPathTitle)
                    .font(.body)
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("diskUsageTitle")

                if !viewModel.currentPath.isEmpty {
                    Text(currentPathSubtitle)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("当前位置：\(currentPathTitle)")
            .accessibilityValue(viewModel.currentPath.isEmpty ? "根目录" : currentPathSubtitle)

            Spacer()

            // 刷新按钮
            Button(action: {
                Task {
                    await refreshDisplayedData()
                }
            }) {
                Label("刷新", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.bordered)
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
            await refreshDisplayedData()
        }
        .accessibilityIdentifier("diskItemsList")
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

            Button {
                viewModel.cancelScan()
            } label: {
                Label("停止扫描", systemImage: "xmark.circle")
            }
            .buttonStyle(.bordered)
            .accessibilityLabel("停止扫描")
            .accessibilityHint("取消当前磁盘扫描")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
    }

    /// 扫描不完整警告
    private func warningBanner(message: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.orange)
                .accessibilityHidden(true)

            Text(message)
                .font(.caption)
                .foregroundColor(.primary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer()
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(Color.orange.opacity(0.12))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("警告：\(message)")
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
                    await refreshDisplayedData()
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

    private func refreshDisplayedData() async {
        if AppEnvironment.isUITesting {
            viewModel.loadSampleDataForUITests()
        } else {
            await viewModel.refreshData()
        }
    }
}

// MARK: - Preview

#Preview {
    DiskUsageListView()
}
