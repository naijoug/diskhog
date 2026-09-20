# DiskHog 实现任务列表

> 状态：历史实现记录（2026-09-20 核对）。勾选项记录当时的进展，不代表当前 checkout 已通过验证。当前验证入口见[测试指南](../../../DiskHog/docs/TESTING_GUIDE.md)，本列表不作为无关任务的执行清单。

- [x] 1. 创建 Xcode 项目和基础结构
  - 创建新的 macOS App 项目，使用 SwiftUI 和 Swift 语言
  - 配置项目为菜单栏应用（MenuBarExtra）
  - 设置最低系统版本为 macOS 13.0
  - 创建目录结构：Models/、Services/、ViewModels/、Views/
  - 配置 App 图标和显示名称为 "DiskHog"
  - _需求: 1.1, 3.1, 3.2, 3.3, 4.1_

- [x] 2. 实现数据模型层
  - 创建 `Models/DiskItem.swift`，定义 DiskItem 结构体，包含 id、name、path、size、isDirectory、children、lastModified 属性
  - 创建 `Models/DiskSnapshot.swift`，定义 DiskSnapshot 结构体，包含 id、date、totalSize、availableSize、topItems 属性
  - 创建 `Models/ChartDataPoint.swift`，定义 ChartDataPoint 结构体用于图表数据
  - 为所有模型实现 Codable 协议以支持序列化
  - 为所有模型实现 Identifiable 协议
  - _需求: 1.4, 2.2, 6.2_

- [x] 3. 实现磁盘扫描服务
  - 创建 `Services/DiskScanService.swift` 类
  - 实现 `scanDirectory(at:maxDepth:)` 异步方法，递归扫描目录并返回 DiskItem
  - 实现 `calculateDirectorySize(at:)` 方法，计算目录的总大小
  - 实现 `getTopLevelDirectories()` 方法，获取用户主目录的顶级目录列表
  - 添加 `@Published var scanProgress: Double` 和 `isScanning: Bool` 属性用于进度跟踪
  - 实现权限错误处理，捕获并跳过无权限访问的目录
  - 使用 FileManager 获取文件和目录信息
  - _需求: 6.1, 6.2, 6.3, 6.5_

- [x] 4. 实现数据存储服务
  - 创建 `Services/StorageService.swift` 类
  - 实现 `saveSnapshot(_:)` 方法，将 DiskSnapshot 保存为 JSON 文件到 `~/Library/Application Support/DiskHog/`
  - 实现 `loadSnapshots()` 方法，从文件系统加载所有快照
  - 实现 `deleteOldSnapshots(olderThan:)` 方法，删除超过指定天数的旧快照
  - 实现 `getLatestSnapshot()` 方法，获取最新的快照
  - 创建应用支持目录（如果不存在）
  - 使用 JSONEncoder/JSONDecoder 进行序列化
  - _需求: 2.2, 6.4_

- [x] 5. 实现图表数据服务
  - 创建 `Services/ChartDataService.swift` 类
  - 实现 `prepareLineChartData(from:)` 方法，将快照数组转换为折线图数据点
  - 实现 `preparePieChartData(from:)` 方法，将快照转换为饼图数据点
  - 实现 `aggregateByCategory(items:)` 方法，按类别（应用、文档、媒体等）聚合磁盘项
  - 实现文件分类逻辑，根据路径和扩展名判断类别
  - _需求: 2.3, 2.4, 2.5, 2.6_

- [x] 6. 实现磁盘占用 ViewModel
  - 创建 `ViewModels/DiskUsageViewModel.swift` 类，标记为 @MainActor
  - 添加 @Published 属性：rootItems、currentPath、isLoading、scanProgress、errorMessage
  - 注入 DiskScanService 和 StorageService 依赖
  - 实现 `startScan()` 异步方法，启动磁盘扫描并更新 rootItems
  - 实现 `navigateToItem(_:)` 方法，导航到子目录
  - 实现 `navigateBack()` 方法，返回上级目录
  - 实现 `refreshData()` 异步方法，重新扫描当前目录
  - 处理扫描过程中的错误并更新 errorMessage
  - _需求: 1.3, 1.4, 5.1, 5.2, 5.4, 6.3, 6.4_

- [x] 7. 实现统计 ViewModel
  - 创建 `ViewModels/StatisticsViewModel.swift` 类，标记为 @MainActor
  - 添加 @Published 属性：snapshots、selectedChartType、lineChartData、pieChartData
  - 定义 ChartType 枚举（line、pie）
  - 注入 StorageService 和 ChartDataService 依赖
  - 实现 `loadStatistics()` 异步方法，加载快照并准备图表数据
  - 实现 `switchChartType(_:)` 方法，切换图表类型
  - _需求: 2.1, 2.3, 2.4, 2.5, 2.6_

- [x] 8. 实现菜单栏应用入口
  - 修改 `DiskHogApp.swift`，使用 MenuBarExtra 创建菜单栏应用
  - 设置菜单栏图标为 "externaldrive.fill" SF Symbol
  - 设置菜单栏标题为 "DiskHog"
  - 使用 `.menuBarExtraStyle(.window)` 显示窗口样式
  - 添加应用标语 "Find what's hogging your disk" 到 Info.plist
  - _需求: 1.1, 1.2, 4.1, 4.2, 4.3_

- [x] 9. 实现磁盘占用列表视图
  - 创建 `Views/DiskUsageListView.swift`
  - 使用 @StateObject 注入 DiskUsageViewModel
  - 实现导航栏，显示当前路径和返回按钮
  - 实现 List 视图，显示 rootItems 或 currentPath 的子项
  - 为每个项目使用 DiskItemRow 组件
  - 添加刷新按钮，调用 viewModel.refreshData()
  - 显示加载指示器（当 isLoading 为 true）
  - 显示错误消息（如果 errorMessage 不为空）
  - 在视图出现时调用 viewModel.startScan()
  - _需求: 1.2, 1.3, 1.4, 1.5, 5.1, 5.2, 5.4, 6.3_

- [x] 10. 实现磁盘项行组件
  - 创建 `Views/DiskItemRow.swift`
  - 接收 DiskItem 和 totalSize 参数
  - 使用 HStack 布局：图标、名称/路径、大小/百分比
  - 根据 isDirectory 显示不同图标（folder.fill 或 doc.fill）
  - 实现 `formatBytes(_:)` 辅助方法，格式化字节为可读格式（KB、MB、GB）
  - 计算并显示占用百分比
  - 使用 .font() 和 .foregroundColor() 设置样式
  - 添加点击手势，如果是目录则导航进入
  - _需求: 1.4, 5.1, 5.3_

- [x] 11. 实现统计图表视图
  - 创建 `Views/StatisticsView.swift`
  - 使用 @StateObject 注入 StatisticsViewModel
  - 实现图表类型切换器（Picker），绑定到 selectedChartType
  - 使用 Swift Charts 实现折线图，显示 lineChartData
  - 使用 Swift Charts 实现饼图，显示 pieChartData
  - 根据 selectedChartType 条件渲染对应图表
  - 添加日期范围标签和图例
  - 在视图出现时调用 viewModel.loadStatistics()
  - _需求: 2.1, 2.3, 2.4, 2.5, 2.6_

- [x] 12. 实现主内容视图和导航
  - 创建 `Views/ContentView.swift` 作为主容器
  - 使用 TabView 或自定义导航，包含两个标签页：磁盘占用、统计
  - 第一个标签页显示 DiskUsageListView
  - 第二个标签页显示 StatisticsView
  - 设置窗口大小为合适的尺寸（例如 600x800）
  - 添加应用标语到视图顶部或关于页面
  - _需求: 1.2, 2.1, 4.2_

- [x] 13. 实现每日快照自动创建
  - 在 DiskHogApp 中添加定时器或使用 NSBackgroundActivityScheduler
  - 检查是否需要创建今日快照（检查最新快照日期）
  - 如果需要，在后台线程执行扫描并创建快照
  - 调用 StorageService.saveSnapshot() 保存快照
  - 调用 StorageService.deleteOldSnapshots(olderThan: 90) 清理旧快照
  - _需求: 2.2_

- [x] 14. 实现错误处理和日志
  - 创建 `Models/DiskHogError.swift`，定义错误枚举
  - 实现 LocalizedError 协议，提供中文错误描述
  - 在 DiskScanService 中捕获并抛出适当的错误
  - 在 ViewModel 中捕获错误并更新 errorMessage
  - 在视图中显示错误警告（使用 .alert() 修饰符）
  - 创建简单的日志记录机制（可选，写入文件）
  - _需求: 6.5_

- [x] 15. 实现权限请求和首次启动体验
  - 检测是否有完全磁盘访问权限
  - 如果没有权限，显示引导界面，说明如何授予权限
  - 创建 `Views/WelcomeView.swift`，显示欢迎信息和权限说明
  - 添加"打开系统偏好设置"按钮，使用 NSWorkspace 打开隐私设置
  - 在首次启动时显示 WelcomeView
  - _需求: 6.1, 6.5_

- [x] 16. 优化性能和用户体验
  - 在 DiskScanService 中实现批量更新（每 100 个文件更新一次进度）
  - 设置默认扫描深度限制为 5 层
  - 实现扫描缓存机制（5 分钟有效期）
  - 在 DiskUsageListView 中使用 LazyVStack 优化长列表
  - 添加下拉刷新手势
  - 实现图表数据采样（超过 90 天时）
  - _需求: 6.3, 6.4_

- [x] 17. 添加单元测试
  - 创建 `DiskHogTests` 测试目标
  - 为 DiskScanService 编写测试：测试目录扫描和大小计算
  - 为 StorageService 编写测试：测试快照保存和加载
  - 为 ChartDataService 编写测试：测试数据转换逻辑
  - 为 ViewModel 编写测试：测试业务逻辑和状态变化
  - 创建测试数据目录结构
  - _需求: 所有需求_

- [x] 18. 添加 UI 测试
  - 创建 `DiskHogUITests` 测试目标
  - 测试菜单栏点击和窗口显示
  - 测试列表导航和返回功能
  - 测试图表类型切换
  - 测试刷新功能
  - _需求: 1.2, 2.5, 2.6, 5.2_

- [x] 19. 配置应用图标和资源
  - 设计并添加应用图标到 Assets.xcassets
  - 创建不同尺寸的图标（16x16 到 1024x1024）
  - 配置菜单栏图标（支持深色模式）
  - 添加 SF Symbols 图标资源
  - 配置 Info.plist：应用名称、版本、权限说明
  - _需求: 3.4, 4.1, 4.3_

- [x] 20. 实现辅助功能支持
  - 为所有交互元素添加 .accessibilityLabel()
  - 为图表添加 .accessibilityValue() 描述
  - 测试 VoiceOver 导航
  - 确保键盘导航可用
  - 支持动态字体大小（使用 .font(.body) 等）
  - _需求: 3.4_

- [x] 21. 构建和打包应用
  - 配置 Release 构建设置
  - 启用编译器优化
  - 配置代码签名（使用开发者证书）
  - 启用 Hardened Runtime
  - 创建 DMG 安装包
  - 测试在干净的 macOS 系统上安装
  - _需求: 所有需求_
