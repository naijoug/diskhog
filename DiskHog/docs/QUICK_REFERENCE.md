# DiskHog 快速参考

## 🚀 快速开始

### 运行应用
```bash
# 在 Xcode 中打开项目
open DiskHog/DiskHog.xcodeproj

# 或使用命令行构建
xcodebuild -project DiskHog/DiskHog.xcodeproj -scheme DiskHog -configuration Debug
```

### 授予权限
1. 系统设置 → 隐私与安全性 → 完全磁盘访问权限
2. 添加 DiskHog 并启用

## 📁 项目结构

```
DiskHog/
├── DiskHog/          # 源代码
├── docs/             # 📚 所有文档
├── scripts/          # 🔧 所有脚本
└── *Tests/           # 测试代码
```

## 🔧 常用脚本

| 脚本 | 用途 |
|------|------|
| `scripts/build-release.sh` | 构建发布版本 |
| `scripts/create-dmg.sh` | 创建 DMG 安装包 |
| `scripts/verify-build-config.sh` | 验证构建配置 |
| `scripts/test-permission-detection.sh` | 测试权限检测 |

## 📚 文档索引

| 文档 | 内容 |
|------|------|
| `README.md` | 项目概述 |
| `BUILD_README.md` | 构建说明 |
| `TESTING_GUIDE.md` | 测试指南 |
| `PERMISSION_DETECTION.md` | 权限检测详解 |
| `SANDBOX_AND_PERMISSIONS.md` | **分发模型与权限** ⭐⭐ |
| `OPTIMIZATION_SUMMARY.md` | 最新优化记录 |
| `CHANGELOG.md` | 更新日志 |
| `ACCESSIBILITY.md` | 无障碍功能 |
| `DISTRIBUTION_CHECKLIST.md` | 发布检查清单 |

## 🐛 调试权限问题

### 查看日志
在 Debug 模式下运行应用，查看控制台输出：
```
[时间] [DEBUG] 开始检测完全磁盘访问权限...
[时间] [DEBUG] 检查 TCC.db: ...
[时间] [INFO] ✅ 检测到完全磁盘访问权限
```

### 运行测试脚本
```bash
./scripts/test-permission-detection.sh
```

### 常见问题
- **已授权但显示未授权**: 
  - 重启应用（Cmd+Q 完全退出）
  - 查看日志确认检测路径是当前用户主目录
  - 详见 `SANDBOX_AND_PERMISSIONS.md`
- **界面未刷新**: 应用会在激活时自动检测
- **所有检测都失败**: 
  - 检查系统设置中的权限
  - 确认应用使用真实用户主目录
  - 运行 `./scripts/test-permission-detection.sh`

## 🎯 核心功能

### 权限管理
- **位置**: `Services/PermissionManager.swift`
- **功能**: 检测完全磁盘访问权限
- **方法**: TCC.db + 受保护目录检测

### 磁盘扫描
- **位置**: `Services/DiskScanService.swift`
- **功能**: 扫描文件系统并计算大小

### 数据存储
- **位置**: `Services/StorageService.swift`
- **功能**: 保存和加载快照数据

### 图表服务
- **位置**: `Services/ChartDataService.swift`
- **功能**: 生成统计图表数据

## 🧪 测试

### 运行所有测试
```bash
xcodebuild test -project DiskHog/DiskHog.xcodeproj -scheme DiskHog
```

### 测试覆盖
- ✅ DiskScanService
- ✅ StorageService
- ✅ ChartDataService
- ✅ DiskUsageViewModel
- ✅ StatisticsViewModel

## 📦 构建发布

### 步骤
1. 更新版本号
2. 运行 `scripts/verify-build-config.sh`
3. 运行 `scripts/build-release.sh`
4. 运行 `scripts/create-dmg.sh`
5. 测试 DMG 安装包

### 检查清单
参考 `DISTRIBUTION_CHECKLIST.md`

## 🔑 快捷键

| 快捷键 | 功能 |
|--------|------|
| Cmd+Q | 退出应用 |
| Cmd+R | 刷新扫描 |
| Cmd+, | 打开设置 |

## 💡 开发提示

### 添加新功能
1. 更新 `Services/` 中的业务逻辑
2. 更新 `ViewModels/` 中的视图模型
3. 更新 `Views/` 中的界面
4. 添加测试到 `*Tests/`

### 调试技巧
- 使用 `Logger.shared.debug()` 输出调试信息
- 在 Debug 模式下会显示详细日志
- 使用 Xcode 的 Instruments 分析性能

### 代码规范
- 使用中文注释
- 遵循 Swift 命名规范
- 添加 accessibility 标签
- 编写单元测试

## 🆘 获取帮助

### 问题排查
1. 查看控制台日志
2. 运行测试脚本
3. 检查文档
4. 查看 Git 历史

### 相关文档
- 权限问题: `PERMISSION_DETECTION.md`
- 构建问题: `BUILD_README.md`
- 测试问题: `TESTING_GUIDE.md`
