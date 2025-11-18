# DiskHog 图标资源参考

## SF Symbols 使用清单

DiskHog 应用中使用的 SF Symbols 图标：

### 菜单栏和应用图标
- `externaldrive.fill` - 主菜单栏图标（临时）
- `externaldrive` - 外部驱动器（未填充版本）

### 文件和文件夹图标
- `folder.fill` - 文件夹图标
- `doc.fill` - 文档图标
- `doc` - 文档图标（未填充）

### 导航和操作
- `chevron.left` - 返回按钮
- `chevron.right` - 前进按钮
- `arrow.clockwise` - 刷新按钮
- `xmark.circle.fill` - 关闭/清除按钮

### 图表和统计
- `chart.line.uptrend.xyaxis` - 折线图
- `chart.pie.fill` - 饼图
- `chart.bar.fill` - 柱状图

### 状态和提示
- `exclamationmark.triangle.fill` - 警告
- `checkmark.circle.fill` - 成功
- `info.circle.fill` - 信息
- `lock.fill` - 权限/锁定

### 扫描和进度
- `magnifyingglass` - 搜索/扫描
- `arrow.triangle.2.circlepath` - 同步/刷新

## 自定义图标资源

### AppIcon.appiconset
应用程序图标，显示在 Dock、Finder 和启动台中。

### MenuBarIcon.imageset
菜单栏图标，支持浅色和深色模式。

## 图标使用指南

### 在代码中使用 SF Symbols
```swift
Image(systemName: "externaldrive.fill")
    .foregroundColor(.primary)
```

### 使用自定义图标
```swift
Image("MenuBarIcon")
    .renderingMode(.template)
```

### 菜单栏图标
```swift
MenuBarExtra("DiskHog", systemImage: "externaldrive.fill") {
    // 或使用自定义图标：
    // MenuBarExtra("DiskHog", image: "MenuBarIcon") {
    ContentView()
}
```

## 辅助功能

所有图标都应该配合适当的辅助功能标签：

```swift
Image(systemName: "folder.fill")
    .accessibilityLabel("文件夹")
```

## 图标颜色

### 系统颜色
- `.primary` - 主要内容颜色（自动适应深色模式）
- `.secondary` - 次要内容颜色
- `.accentColor` - 强调色

### 语义颜色
- `.red` - 错误、警告
- `.green` - 成功
- `.blue` - 信息、链接
- `.orange` - 警示

## 注意事项

1. **模板渲染**：菜单栏图标应使用模板渲染模式
2. **深色模式**：确保所有图标在深色模式下清晰可见
3. **尺寸一致**：保持图标尺寸在界面中的一致性
4. **辅助功能**：为所有图标提供有意义的标签
5. **性能**：优先使用 SF Symbols，它们经过优化且支持动态类型
