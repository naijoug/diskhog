# DiskHog 设计文档

> 状态：历史 MVP 设计（2026-09-20 核对）。下文接口示例、日志文件和分发设想保留为设计历史；当前模块、依赖归属和控制台日志行为见[架构指南](../../../DiskHog/docs/guides/architecture.md)。不要据此恢复旧实现。

## 概述

DiskHog 是一个使用 Swift 和 SwiftUI 构建的 macOS 原生应用程序，提供磁盘空间分析和监控功能。应用程序采用菜单栏应用（Menu Bar App）架构，提供轻量级的用户界面和高效的磁盘扫描能力。

## 架构

### 应用架构模式

采用 MVVM (Model-View-ViewModel) 架构模式：

```
┌─────────────────────────────────────────┐
│         SwiftUI Views (UI Layer)        │
│  - MenuBarView                          │
│  - DiskUsageListView                    │
│  - StatisticsView                       │
└──────────────┬──────────────────────────┘
               │
┌──────────────▼──────────────────────────┐
│      ViewModels (Presentation)          │
│  - DiskUsageViewModel                   │
│  - StatisticsViewModel                  │
└──────────────┬──────────────────────────┘
               │
┌──────────────▼──────────────────────────┐
│       Services (Business Logic)         │
│  - DiskScanService                      │
│  - StorageService                       │
│  - ChartDataService                     │
└──────────────┬──────────────────────────┘
               │
┌──────────────▼──────────────────────────┐
│         Models (Data Layer)             │
│  - DiskItem                             │
│  - DiskSnapshot                         │
│  - ChartData                            │
└─────────────────────────────────────────┘
```

### 技术栈

- **语言**: Swift 5.9+
- **UI 框架**: SwiftUI
- **最低系统**: macOS 13.0 (Ventura)
- **数据持久化**: UserDefaults / JSON 文件存储
- **图表库**: Swift Charts (原生)

## 组件和接口

### 1. 模型层 (Models)

#### DiskItem
```swift
struct DiskItem: Identifiable, Codable {
    let id: UUID
    let name: String
    let path: URL
    let size: Int64  // 字节
    let isDirectory: Bool
    var children: [DiskItem]?
    let lastModified: Date
}
```

#### DiskSnapshot
```swift
struct DiskSnapshot: Identifiable, Codable {
    let id: UUID
    let date: Date
    let totalSize: Int64
    let availableSize: Int64
    let topItems: [DiskItem]  // 前 20 个最大项
}
```

#### ChartDataPoint
```swift
struct ChartDataPoint: Identifiable {
    let id: UUID
    let date: Date
    let usedSpace: Int64
    let category: String?  // 用于饼图分类
}
```

### 2. 服务层 (Services)

#### DiskScanService
负责扫描文件系统并计算磁盘占用。

```swift
class DiskScanService: ObservableObject {
    @Published var scanProgress: Double = 0.0
    @Published var isScanning: Bool = false
    
    func scanDirectory(at url: URL, maxDepth: Int) async throws -> DiskItem
    func calculateDirectorySize(at url: URL) throws -> Int64
    func getTopLevelDirectories() -> [URL]
}
```

**关键功能**:
- 异步扫描文件系统
- 递归计算目录大小
- 处理权限错误
- 进度报告

#### StorageService
管理磁盘快照的持久化存储。

```swift
class StorageService {
    func saveSnapshot(_ snapshot: DiskSnapshot) throws
    func loadSnapshots() throws -> [DiskSnapshot]
    func deleteOldSnapshots(olderThan days: Int) throws
    func getLatestSnapshot() -> DiskSnapshot?
}
```

**存储策略**:
- 使用 JSON 文件存储在 `~/Library/Application Support/DiskHog/`
- 每日自动创建快照（最多保留 90 天）
- 文件命名: `snapshot_YYYY-MM-DD.json`

#### ChartDataService
处理图表数据的转换和准备。

```swift
class ChartDataService {
    func prepareLineChartData(from snapshots: [DiskSnapshot]) -> [ChartDataPoint]
    func preparePieChartData(from snapshot: DiskSnapshot) -> [ChartDataPoint]
    func aggregateByCategory(items: [DiskItem]) -> [String: Int64]
}
```

### 3. ViewModel 层

#### DiskUsageViewModel
```swift
@MainActor
class DiskUsageViewModel: ObservableObject {
    @Published var rootItems: [DiskItem] = []
    @Published var currentPath: [DiskItem] = []
    @Published var isLoading: Bool = false
    @Published var scanProgress: Double = 0.0
    @Published var errorMessage: String?
    
    private let scanService: DiskScanService
    private let storageService: StorageService
    
    func startScan() async
    func navigateToItem(_ item: DiskItem)
    func navigateBack()
    func refreshData() async
}
```

#### StatisticsViewModel
```swift
@MainActor
class StatisticsViewModel: ObservableObject {
    @Published var snapshots: [DiskSnapshot] = []
    @Published var selectedChartType: ChartType = .line
    @Published var lineChartData: [ChartDataPoint] = []
    @Published var pieChartData: [ChartDataPoint] = []
    
    private let storageService: StorageService
    private let chartService: ChartDataService
    
    func loadStatistics() async
    func switchChartType(_ type: ChartType)
}

enum ChartType {
    case line
    case pie
}
```

### 4. 视图层 (Views)

#### MenuBarView
菜单栏主入口，使用 `MenuBarExtra`。

```swift
@main
struct DiskHogApp: App {
    var body: some Scene {
        MenuBarExtra("DiskHog", systemImage: "externaldrive.fill") {
            ContentView()
        }
        .menuBarExtraStyle(.window)
    }
}
```

#### DiskUsageListView
显示磁盘占用列表的主视图。

**组件**:
- 导航栏（显示当前路径）
- 列表视图（显示项目）
- 每个项目显示：图标、名称、大小、占用百分比
- 加载指示器
- 刷新按钮

#### StatisticsView
统计图表视图。

**组件**:
- 图表类型切换器（折线图/饼图）
- 折线图：显示每日磁盘占用趋势
- 饼图：显示当前磁盘占用分布（按目录分类）
- 日期范围选择器

#### 辅助视图

**DiskItemRow**
```swift
struct DiskItemRow: View {
    let item: DiskItem
    let totalSize: Int64
    
    var body: some View {
        HStack {
            Image(systemName: item.isDirectory ? "folder.fill" : "doc.fill")
            VStack(alignment: .leading) {
                Text(item.name)
                Text(item.path.path)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing) {
                Text(formatBytes(item.size))
                Text("\(percentage)%")
                    .font(.caption)
            }
        }
    }
}
```

## 数据模型

### 文件系统扫描策略

1. **初始扫描**: 扫描用户主目录的顶级文件夹
2. **按需加载**: 用户点击目录时才扫描子目录
3. **缓存机制**: 已扫描的目录结果缓存 5 分钟
4. **权限处理**: 捕获并记录无权限访问的目录

### 数据分类

磁盘项目按以下类别分组（用于饼图）:
- Applications（应用程序）
- Documents（文档）
- Downloads（下载）
- Media（媒体文件：图片、视频、音频）
- Development（开发相关：代码、缓存）
- System（系统文件）
- Other（其他）

分类规则基于文件路径和扩展名。

## 错误处理

### 错误类型

```swift
enum DiskHogError: LocalizedError {
    case permissionDenied(path: String)
    case scanFailed(reason: String)
    case storageError(reason: String)
    case invalidPath
    
    var errorDescription: String? {
        switch self {
        case .permissionDenied(let path):
            return "无法访问: \(path)"
        case .scanFailed(let reason):
            return "扫描失败: \(reason)"
        case .storageError(let reason):
            return "存储错误: \(reason)"
        case .invalidPath:
            return "无效的路径"
        }
    }
}
```

### 错误处理策略

1. **权限错误**: 显示提示，跳过该目录，继续扫描
2. **存储错误**: 显示警告，但不影响当前会话
3. **扫描失败**: 显示错误消息，允许重试
4. **所有错误**: 记录到日志文件用于调试

## 性能优化

### 扫描优化

1. **异步扫描**: 使用 Swift Concurrency (async/await)
2. **批量处理**: 每次处理 100 个文件后更新 UI
3. **深度限制**: 默认扫描深度限制为 5 层
4. **大小阈值**: 忽略小于 1MB 的文件（可配置）

### UI 优化

1. **虚拟化列表**: 使用 SwiftUI List 的懒加载
2. **图表采样**: 超过 90 天的数据进行采样显示
3. **后台刷新**: 每日快照在后台线程创建

## 测试策略

### 单元测试

- **DiskScanService**: 测试目录扫描和大小计算
- **StorageService**: 测试快照保存和加载
- **ChartDataService**: 测试数据转换逻辑
- **ViewModel**: 测试业务逻辑和状态管理

### 集成测试

- 完整的扫描流程测试
- 快照创建和恢复测试
- 图表数据生成测试

### UI 测试

- 菜单栏交互测试
- 列表导航测试
- 图表切换测试

### 测试数据

创建测试文件系统结构：
```
TestData/
├── LargeFolder/ (1GB)
├── MediumFolder/ (100MB)
├── SmallFolder/ (10MB)
└── EmptyFolder/
```

## 用户体验设计

### 视觉设计

- **配色方案**: 使用 macOS 系统颜色
- **图标**: SF Symbols
- **字体**: 系统默认字体
- **深色模式**: 完全支持

### 交互设计

1. **首次启动**: 显示欢迎界面，请求必要权限
2. **扫描过程**: 显示进度条和当前扫描路径
3. **列表交互**: 单击展开目录，右键显示上下文菜单
4. **图表交互**: 悬停显示详细数据，点击切换视图

### 辅助功能

- 支持 VoiceOver
- 支持键盘导航
- 支持动态字体大小

## 部署和分发

### 构建配置

- **开发版本**: Debug 配置，包含日志
- **发布版本**: Release 配置，优化性能

### 应用签名

- 使用 Apple Developer 证书签名
- 启用 Hardened Runtime
- 公证（Notarization）

### 分发方式

1. **直接下载**: DMG 文件
2. **未来考虑**: Mac App Store

## 安全和隐私

### 权限要求

- **完全磁盘访问权限**: 扫描所有文件系统
- **文件系统访问**: 读取文件元数据

### 隐私保护

- 所有数据存储在本地
- 不收集用户数据
- 不进行网络通信
- 遵循 Apple 隐私指南

## 未来扩展

### 第一阶段后的功能

1. **智能清理建议**: 识别可删除的文件
2. **重复文件检测**: 查找重复内容
3. **导出报告**: 生成 PDF 或 CSV 报告
4. **自定义扫描**: 用户选择特定目录扫描
5. **通知功能**: 磁盘空间不足时提醒
