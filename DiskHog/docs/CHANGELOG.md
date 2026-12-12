# DiskHog 更新日志

> 状态：历史变更记录。各条目的日期、命令和验证结果只对应当时版本。当前开发与发布流程见[文档导航](./guides/README.md)，不要将历史“测试通过”视为当前验证结果。

## [1.3.0 候选版](./releases/1.3.0.md) - 2026-12-12

- 支持按增长率排序、查看日均变化、设置增长提醒和按扫描根排查失败原因。
- 新增 Xcode 项目归因、CSV 导出、子目录占比和磁盘余量估算。
- 修复深层目录缺少基准时可能误报增长的问题。

## [未发布] - 2026-09-22

- 扫描服务的同步文件访问保留在主 actor；每次后台扫描通过可安全传递的工厂创建独立 `FileManager`，消除跨隔离域共享实例的编译警告。
- 增加文件管理器在后台创建及执行扫描的回归测试；arm64 单元测试 106 项通过。
- 将本次测试摘录、编译诊断与源码校验值保存到仓库，校正发布计划中的过时状态。现有 DMG 早于本次修复，公证与真实权限验收仍未完成。详见[验证记录](./validation/2026-09-22-review-fixes.md)。

## [未发布] - 2026-09-20

### 修复

- 记录深层目录的遍历失败，避免把不完整扫描写入历史。
- 文件在扫描中消失时保留其余可访问项目，并将结果标为不完整，不再丢弃整个父目录的结果。
- 修复扫描深度缓存混用、权限恢复后仍复用旧结果、失效符号链接扫描失败。
- 初次扫描、刷新和目录下钻统一支持取消，取消后的结果不会写入快照。
- 刷新子目录后同步父目录大小，返回时保留更新结果。
- 修复顶级目录分类、饼图颜色不一致、单日折线图无可见数据点，以及固定高度导致头部裁切。
- 后台快照检查合并并发请求；停止调度时取消扫描，保存前重新确认权限与当日快照，避免覆盖前台结果。
- 切换时区后按实际文件路径清理过期记录；历史文件全部不可读时显示错误。
- 保存或清理历史失败时显示警告，同时保留可用的扫描结果。
- 打包时使用独立挂载路径，避免路径空格或同名已挂载镜像干扰，并在失败时清理自身挂载。
- 权限引导补充使用加号添加当前构建的步骤，新增“显示应用位置”，并允许内容滚动以避免操作按钮被裁切。
- 启动时先显示权限引导，完成检测后才进入扫描页面，避免检测前短暂启动扫描。

### 改进与验证

- 新快照只保留顶级项目摘要，旧版包含子目录的 JSON 仍可读取。
- 测试启动使用内存存储并禁用后台调度，增加真实文件系统集成测试及原生菜单栏入口测试。
- 在 Apple Silicon 和 Rosetta x86_64 下运行测试，增加 5,000 文件目录及 10,000 文件快照摘要案例。
- 本版本尚未完成公证和干净账户验收，具体证据与限制见[发布验证记录](./plans/2026-09-20-functional-release-validation.md)。

## [未发布] - 2025-11-18

### 🔄 架构调整

#### 权限模型与分发方式对齐
- 移除 App Sandbox entitlement，转向直接发行模型
- `PermissionManager` 不再围绕沙盒容器路径做权限修正
- 文档更新为 Full Disk Access + 直接发行的当前实现

### ✨ 新增功能

#### 菜单栏退出选项
- 在菜单栏添加"退出 DiskHog"菜单项
- 支持 Cmd+Q 快捷键退出应用
- 位置: `DiskHogApp.swift`

#### 自动权限刷新
- 应用激活时自动检测权限变化
- 从系统设置返回时自动刷新界面
- 无需手动点击"检查权限"按钮
- 位置: `ContentView.swift`

### 🔧 改进

#### 权限检测逻辑重写
- **多层检测策略**:
  - 方法1: TCC.db 检测（最可靠）
  - 方法2: 受保护目录检测（Safari、Mail、Messages）
- **详细调试日志**:
  - Debug 模式下输出每个检测步骤
  - 使用 ✅/❌ 图标清晰显示状态
  - 记录错误代码和详细原因
- **更健壮的错误处理**:
  - 检查目录是否存在
  - 处理各种权限错误
  - 提供清晰的失败原因
- 位置: `Services/PermissionManager.swift`

### 📁 项目结构优化

#### 文档整理
所有 `.md` 文档已移至 `docs/` 目录：
- ACCESSIBILITY.md
- BUILD_CONFIGURATION.md
- BUILD_README.md
- DISTRIBUTION_CHECKLIST.md
- README.md
- TASK_21_SUMMARY.md
- TESTING_GUIDE.md
- .project-setup.md

#### 脚本整理
所有 `.sh` 脚本已移至 `scripts/` 目录：
- build-and-package.sh
- build-release.sh
- create-dmg.sh
- verify-build-config.sh

### 📚 新增文档

#### QUICK_REFERENCE.md
快速参考指南，包含：
- 快速开始步骤
- 项目结构概览
- 常用脚本索引
- 文档索引
- 调试技巧
- 开发提示

#### PERMISSION_DETECTION.md
权限检测详解，包含：
- 权限检测方法说明
- 授权步骤指南
- 调试权限问题
- 常见问题解决方案
- 技术实现细节
- 开发建议

#### OPTIMIZATION_SUMMARY.md
优化总结，记录：
- 项目结构优化
- Bug 修复详情
- 技术实现细节
- 新增工具说明

#### PROJECT_STRUCTURE.md
项目结构导航，提供：
- 目录结构说明
- 快速导航链接
- 最新更新指引

#### CHANGELOG.md
更新日志（本文档），记录：
- 版本历史
- 功能变更
- Bug 修复
- 文档更新

### 🔧 新增工具

#### test-permission-detection.sh
权限检测测试脚本：
- 检查 TCC.db 访问权限
- 检查受保护目录访问权限
- 提供清晰的测试结果
- 显示授权指导

使用方法：
```bash
./scripts/test-permission-detection.sh
```

### 🐛 Bug 修复

#### 修复 #1: 菜单栏无退出选项
**问题**: 用户无法从菜单栏退出应用

**解决**: 添加退出菜单项和快捷键

**影响文件**:
- `DiskHogApp.swift`

#### 修复 #2: 授权后界面不刷新
**问题**: 用户授权后返回应用，界面仍显示欢迎页面

**解决**: 监听应用激活事件，自动重新检测权限

**影响文件**:
- `ContentView.swift`

#### 修复 #3: 权限检测不可靠
**问题**: 即使授权后，日志仍显示未授权

**当前结论**: 项目已转为直接发行模型，权限检测应基于真实用户主目录，而不是围绕沙盒容器做路径修正。

**解决**: 
1. 移除 App Sandbox entitlement
2. 使用当前用户主目录进行权限检测
3. 保留 TCC.db + 受保护目录的多层检测策略

**影响文件**:
- `Services/PermissionManager.swift`

### 🔄 技术变更

#### 新增依赖
- `import AppKit` 在 `DiskHogApp.swift`
- `import AppKit` 在 `ContentView.swift`

#### API 变更
- `PermissionManager.hasFullDiskAccess()` - 改进实现
- 新增详细的 debug 日志输出

#### 通知监听
- `NSApplication.didBecomeActiveNotification` - 应用激活时触发

### 📊 测试

#### 构建状态
- ✅ Debug 构建成功
- ✅ Release 构建成功
- ✅ AppIcon 和 MenuBarIcon 资源已补齐

#### 测试覆盖
- ✅ 所有现有测试通过
- ✅ 权限检测逻辑已验证
- ✅ 界面刷新机制已验证

### 📝 文档更新

#### 新增
- `docs/QUICK_REFERENCE.md`
- `docs/PERMISSION_DETECTION.md`
- `docs/OPTIMIZATION_SUMMARY.md`
- `docs/PROJECT_STRUCTURE.md`
- `docs/CHANGELOG.md`
- `scripts/test-permission-detection.sh`

#### 更新
- 所有文档已移至 `docs/` 目录
- 所有脚本已移至 `scripts/` 目录

### 🎯 下一步计划

#### 待完成
- [ ] 添加 MenuBarIcon 图标文件
- [ ] 修复 DiskUsageViewModel 中的 unreachable catch 警告
- [ ] 添加权限检测的单元测试
- [ ] 优化首次启动体验

#### 考虑中
- [ ] 添加权限状态指示器
- [ ] 支持手动选择扫描目录
- [ ] 添加扫描进度显示
- [ ] 支持导出扫描结果

---

## 版本说明

### 版本号规则
- 主版本号: 重大功能变更或架构调整
- 次版本号: 新功能添加
- 修订号: Bug 修复和小改进

### 发布流程
1. 更新 CHANGELOG.md
2. 更新版本号
3. 运行所有测试
4. 构建发布版本
5. 创建 Git tag
6. 发布到 GitHub

---

**注意**: 本次更新主要关注项目结构优化和权限检测改进，为后续功能开发打下良好基础。
