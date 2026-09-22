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
    @StateObject private var viewModel: StatisticsViewModel
    
    @MainActor
    init() {
        self.init(
            storageService: AppDependencies.makePreview().storageService,
            chartService: ChartDataService()
        )
    }
    
    init(
        storageService: any SnapshotStoring,
        chartService: ChartDataService
    ) {
        _viewModel = StateObject(
            wrappedValue: StatisticsViewModel(
                storageService: storageService,
                chartService: chartService
            )
        )
    }
    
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
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
            if AppEnvironment.isUITesting {
                if AppEnvironment.usesEmptyStatistics {
                    viewModel.loadEmptyDataForUITests()
                } else {
                    viewModel.loadSampleDataForUITests()
                }
            } else {
                await viewModel.loadStatistics()
            }
        }
    }
    
    // MARK: - View Components
    
    /// 标题栏
    private var headerBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("磁盘占用统计")
                    .font(.body)
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("statisticsTitle")
                
                if !viewModel.snapshots.isEmpty {
                    Text(dateRangeText)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .accessibilityLabel("磁盘占用统计")
            .accessibilityValue(viewModel.snapshots.isEmpty ? "暂无数据" : dateRangeText)
            
            Spacer()
            
            chartTypeSwitcher
        }
        .padding()
    }

    private var chartTypeSwitcher: some View {
        HStack(spacing: 0) {
            chartTypeButton("折线图", type: .line, identifier: "lineChartTypeButton")
            chartTypeButton("饼图", type: .pie, identifier: "pieChartTypeButton")
        }
        .padding(2)
        .frame(width: 200)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(Color(nsColor: .separatorColor), lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("chartTypePicker")
        .accessibilityLabel("图表类型选择器")
        .accessibilityValue(viewModel.selectedChartType == .line ? "折线图" : "饼图")
    }

    private func chartTypeButton(
        _ title: String,
        type: StatisticsViewModel.ChartType,
        identifier: String
    ) -> some View {
        let isSelected = viewModel.selectedChartType == type

        return Button {
            viewModel.switchChartType(type)
        } label: {
            Text(title)
                .font(.caption)
                .fontWeight(isSelected ? .semibold : .regular)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .foregroundColor(isSelected ? .white : .primary)
                .background(
                    RoundedRectangle(cornerRadius: 4)
                        .fill(isSelected ? Color.accentColor : Color.clear)
                )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
        .accessibilityLabel(title)
        .accessibilityValue(isSelected ? "已选择" : "未选择")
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
                        .accessibilityIdentifier("pieChartUnavailableMessage")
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
                .font(.title3)
                .fontWeight(.semibold)
            
            if viewModel.lineChartData.isEmpty {
                Text("暂无数据")
                    .font(.body)
                    .foregroundColor(.secondary)
                    .frame(height: 300)
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel("折线图暂无数据")
            } else {
                Chart(viewModel.lineChartData) { dataPoint in
                    LineMark(
                        x: .value("日期", dataPoint.date),
                        y: .value("已使用空间", Double(dataPoint.usedSpace))
                    )
                    .foregroundStyle(.blue)
                    .interpolationMethod(.catmullRom)

                    PointMark(
                        x: .value("日期", dataPoint.date),
                        y: .value("已使用空间", Double(dataPoint.usedSpace))
                    )
                    .foregroundStyle(.blue)
                    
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
                .accessibilityLabel("磁盘占用趋势折线图")
                .accessibilityValue(lineChartAccessibilityValue)
                .accessibilityHint("显示每日磁盘使用空间的变化趋势")
            }
        }
        .accessibilityIdentifier("lineChart")
    }
    
    /// 饼图视图
    @available(macOS 14.0, *)
    private var pieChartView: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("磁盘占用分布")
                .font(.title3)
                .fontWeight(.semibold)
            
            if viewModel.pieChartData.isEmpty {
                Text("暂无数据")
                    .font(.body)
                    .foregroundColor(.secondary)
                    .frame(height: 400)
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel("饼图暂无数据")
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
                    .chartForegroundStyleScale { (category: String) in
                        colorForCategory(category)
                    }
                    .frame(height: 300)
                    .padding()
                    .accessibilityLabel("磁盘占用分布饼图")
                    .accessibilityValue(pieChartAccessibilityValue)
                    .accessibilityHint("显示不同类别文件占用磁盘空间的比例")
                    .accessibilityIdentifier("pieChart")
                    
                    // 数据列表
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(viewModel.pieChartData) { dataPoint in
                            HStack {
                                Circle()
                                    .fill(colorForCategory(dataPoint.category ?? "未知"))
                                    .frame(width: 12, height: 12)
                                    .accessibilityHidden(true)
                                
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
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier("category.\(dataPoint.category ?? "未知")")
                            .accessibilityLabel("\(dataPoint.category ?? "未知")类别")
                            .accessibilityValue("占用 \(formatBytes(dataPoint.usedSpace))，\(percentageText(for: dataPoint))")
                        }
                    }
                    .accessibilityElement(children: .contain)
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
                        .accessibilityIdentifier("snapshotCountLabel")
                }
            }
        }
    }
    
    /// 加载视图
    private var loadingView: some View {
        VStack(spacing: 16) {
            ProgressView()
                .scaleEffect(1.5)
                .accessibilityLabel("正在加载")
            
            Text("正在加载统计数据...")
                .font(.body)
                .fontWeight(.medium)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("正在加载统计数据")
    }
    
    /// 错误视图
    private func errorView(message: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 48))
                .foregroundColor(.orange)
                .accessibilityLabel("错误图标")
            
            Text("加载失败")
                .font(.body)
                .fontWeight(.semibold)
            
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
            .accessibilityLabel("重试")
            .accessibilityHint("重新加载统计数据")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("加载失败：\(message)")
    }
    
    /// 空状态视图
    private var emptyView: some View {
        VStack(spacing: 16) {
            Image(systemName: "chart.bar")
                .font(.system(size: 48))
                .foregroundColor(.secondary)
                .accessibilityLabel("图表图标")
            
            Text("暂无统计数据")
                .font(.body)
                .fontWeight(.medium)
                .foregroundColor(.secondary)
            
            Text("应用会每日自动创建磁盘快照")
                .font(.body)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("statisticsEmptyState")
        .accessibilityLabel("暂无统计数据，应用会每日自动创建磁盘快照")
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
    
    /// 折线图的辅助功能描述值
    private var lineChartAccessibilityValue: String {
        guard !viewModel.lineChartData.isEmpty else { return "暂无数据" }
        
        let sortedData = viewModel.lineChartData.sorted { $0.date < $1.date }
        guard let first = sortedData.first, let last = sortedData.last else {
            return "暂无数据"
        }
        
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.locale = Locale(identifier: "zh_CN")
        
        let startDate = formatter.string(from: first.date)
        let endDate = formatter.string(from: last.date)
        let startSize = formatBytes(first.usedSpace)
        let endSize = formatBytes(last.usedSpace)
        
        let change = last.usedSpace - first.usedSpace
        let changeText = change >= 0 ? "增加了 \(formatBytes(abs(change)))" : "减少了 \(formatBytes(abs(change)))"
        
        return "从 \(startDate) 的 \(startSize) 到 \(endDate) 的 \(endSize)，\(changeText)"
    }
    
    /// 饼图的辅助功能描述值
    private var pieChartAccessibilityValue: String {
        guard !viewModel.pieChartData.isEmpty else { return "暂无数据" }
        
        let total = viewModel.pieChartData.reduce(0) { $0 + $1.usedSpace }
        let topCategories = viewModel.pieChartData.prefix(3)
        
        let descriptions = topCategories.map { dataPoint -> String in
            let percentage = Double(dataPoint.usedSpace) / Double(total) * 100
            return "\(dataPoint.category ?? "未知") \(String(format: "%.1f", percentage))%"
        }
        
        return "总计 \(formatBytes(total))，主要类别：\(descriptions.joined(separator: "，"))"
    }
}

// MARK: - Preview

#Preview {
    StatisticsView()
}
