//
//  StatisticsView.swift
//  DiskHog
//
//  Created on 2025-11-18.
//

import SwiftUI
import Charts

/// 统计图表视图，显示磁盘占用的历史趋势和分布
struct StatisticsView: View {
    
    // MARK: - Properties
    
    /// 统计 ViewModel
    @StateObject private var viewModel = StatisticsViewModel(
        storageService: try! StorageService(),
        chartService: ChartDataService()
    )
    
    // MARK: - Body
    
    var body: some View {
        VStack(spacing: 0) {
            // 标题栏
            headerBar
            
            Divider()
            
            // 主内容区域
            ZStack {
                if viewModel.isLoading {
                    // 加载指示器
                    loadingView
                } else if let errorMessage = viewModel.errorMessage {
                    // 错误消息
                    errorView(message: errorMessage)
                } else if viewModel.snapshots.isEmpty {
                    // 空状态
                    emptyView
                } else {
                    // 图表内容
                    chartContent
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
                    await viewModel.loadStatistics()
                }
            }
        } message: {
            if let errorMessage = viewModel.errorMessage {
                Text(errorMessage)
            }
        }
        .task {
            // 视图出现时加载统计数据
            await viewModel.loadStatistics()
        }
    }
    
    // MARK: - View Components
    
    /// 标题栏
    private var headerBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("磁盘占用统计")
                    .font(.headline)
                
                if !viewModel.snapshots.isEmpty {
                    Text(dateRangeText)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            
            Spacer()
            
            // 图表类型切换器
            Picker("图表类型", selection: $viewModel.selectedChartType) {
                Text("折线图").tag(StatisticsViewModel.ChartType.line)
                Text("饼图").tag(StatisticsViewModel.ChartType.pie)
            }
            .pickerStyle(.segmented)
            .frame(width: 200)
        }
        .padding()
    }
    
    /// 图表内容
    private var chartContent: some View {
        ScrollView {
            VStack(spacing: 24) {
                // 根据选择的图表类型显示对应图表
                if #available(macOS 14.0, *) {
                    switch viewModel.selectedChartType {
                    case .line:
                        lineChartView
                    case .pie:
                        pieChartView
                    }
                } else {
                    // macOS 13.0 只支持折线图
                    lineChartView
                    Text("饼图需要 macOS 14.0 或更高版本")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                // 图例和说明
                chartLegend
            }
            .padding()
        }
    }
    
    /// 折线图视图
    private var lineChartView: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("磁盘占用趋势")
                .font(.title2)
                .fontWeight(.semibold)
            
            if viewModel.lineChartData.isEmpty {
                Text("暂无数据")
                    .foregroundColor(.secondary)
                    .frame(height: 300)
                    .frame(maxWidth: .infinity)
            } else {
                Chart(viewModel.lineChartData) { dataPoint in
                    LineMark(
                        x: .value("日期", dataPoint.date),
                        y: .value("已使用空间", Double(dataPoint.usedSpace))
                    )
                    .foregroundStyle(.blue)
                    .interpolationMethod(.catmullRom)
                    
                    AreaMark(
                        x: .value("日期", dataPoint.date),
                        y: .value("已使用空间", Double(dataPoint.usedSpace))
                    )
                    .foregroundStyle(
                        .linearGradient(
                            colors: [.blue.opacity(0.3), .blue.opacity(0.05)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .interpolationMethod(.catmullRom)
                }
                .chartXAxis {
                    AxisMarks(values: .automatic) { value in
                        AxisGridLine()
                        AxisValueLabel(format: .dateTime.month().day())
                    }
                }
                .chartYAxis {
                    AxisMarks { value in
                        AxisGridLine()
                        AxisValueLabel {
                            if let bytes = value.as(Double.self) {
                                Text(formatBytes(Int64(bytes)))
                            }
                        }
                    }
                }
                .frame(height: 300)
                .padding()
                .background(Color.gray.opacity(0.05))
                .cornerRadius(12)
            }
        }
    }
    
    /// 饼图视图
    @available(macOS 14.0, *)
    private var pieChartView: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("磁盘占用分布")
                .font(.title2)
                .fontWeight(.semibold)
            
            if viewModel.pieChartData.isEmpty {
                Text("暂无数据")
                    .foregroundColor(.secondary)
                    .frame(height: 400)
                    .frame(maxWidth: .infinity)
            } else {
                VStack(spacing: 16) {
                    // 饼图
                    Chart(viewModel.pieChartData) { dataPoint in
                        SectorMark(
                            angle: .value("大小", Double(dataPoint.usedSpace)),
                            innerRadius: .ratio(0.5),
                            angularInset: 1.5
                        )
                        .foregroundStyle(by: .value("类别", dataPoint.category ?? "未知"))
                        .cornerRadius(4)
                    }
                    .frame(height: 300)
                    .padding()
                    
                    // 数据列表
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(viewModel.pieChartData) { dataPoint in
                            HStack {
                                Circle()
                                    .fill(colorForCategory(dataPoint.category ?? "未知"))
                                    .frame(width: 12, height: 12)
                                
                                Text(dataPoint.category ?? "未知")
                                    .font(.body)
                                
                                Spacer()
                                
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(formatBytes(dataPoint.usedSpace))
                                        .font(.body)
                                        .fontWeight(.medium)
                                    
                                    Text(percentageText(for: dataPoint))
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                    .padding()
                    .background(Color.gray.opacity(0.05))
                    .cornerRadius(12)
                }
            }
        }
    }
    
    /// 图例和说明
    private var chartLegend: some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider()
            
            HStack {
                Image(systemName: "info.circle")
                    .foregroundColor(.secondary)
                
                Text("数据每日自动更新，最多保留 90 天历史记录")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            if !viewModel.snapshots.isEmpty {
                HStack {
                    Image(systemName: "calendar")
                        .foregroundColor(.secondary)
                    
                    Text("共 \(viewModel.snapshots.count) 个快照")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
    }
    
    /// 加载视图
    private var loadingView: some View {
        VStack(spacing: 16) {
            ProgressView()
                .scaleEffect(1.5)
            
            Text("正在加载统计数据...")
                .font(.headline)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    /// 错误视图
    private func errorView(message: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 48))
                .foregroundColor(.orange)
            
            Text("加载失败")
                .font(.headline)
            
            Text(message)
                .font(.body)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            
            Button("重试") {
                Task {
                    await viewModel.loadStatistics()
                }
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    /// 空状态视图
    private var emptyView: some View {
        VStack(spacing: 16) {
            Image(systemName: "chart.bar")
                .font(.system(size: 48))
                .foregroundColor(.secondary)
            
            Text("暂无统计数据")
                .font(.headline)
                .foregroundColor(.secondary)
            
            Text("应用会每日自动创建磁盘快照")
                .font(.body)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    // MARK: - Helper Properties & Methods
    
    /// 日期范围文本
    private var dateRangeText: String {
        guard let firstSnapshot = viewModel.snapshots.last,
              let lastSnapshot = viewModel.snapshots.first else {
            return ""
        }
        
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        formatter.locale = Locale(identifier: "zh_CN")
        
        if viewModel.snapshots.count == 1 {
            return formatter.string(from: firstSnapshot.date)
        } else {
            return "\(formatter.string(from: firstSnapshot.date)) - \(formatter.string(from: lastSnapshot.date))"
        }
    }
    
    /// 格式化字节为可读格式
    private func formatBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useKB, .useMB, .useGB, .useTB]
        return formatter.string(fromByteCount: bytes)
    }
    
    /// 计算百分比文本
    private func percentageText(for dataPoint: ChartDataPoint) -> String {
        let total = viewModel.pieChartData.reduce(0) { $0 + $1.usedSpace }
        guard total > 0 else { return "0%" }
        let percentage = Double(dataPoint.usedSpace) / Double(total) * 100
        return String(format: "%.1f%%", percentage)
    }
    
    /// 为类别返回颜色
    private func colorForCategory(_ category: String) -> Color {
        switch category {
        case "应用程序":
            return .blue
        case "文档":
            return .green
        case "下载":
            return .orange
        case "媒体":
            return .purple
        case "开发":
            return .red
        case "系统":
            return .gray
        case "其他":
            return .brown
        default:
            return .secondary
        }
    }
}

// MARK: - Preview

#Preview {
    StatisticsView()
}
