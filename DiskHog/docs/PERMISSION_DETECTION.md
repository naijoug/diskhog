# 完全磁盘访问权限检测

## 概述

DiskHog 当前按直接发行的 macOS 工具设计，依赖用户授予 **完全磁盘访问权限** 来扫描真实用户目录，而不是沙盒容器中的镜像路径。

`PermissionManager` 通过两个层级做权限判断：
- 读取 `~/Library/Application Support/com.apple.TCC/TCC.db`
- 访问受保护目录：`~/Library/Safari`、`~/Library/Mail`、`~/Library/Messages`

只要任一检测成功，就认为应用已经具备完整扫描所需权限。

## 授予权限步骤

1. 打开“系统设置”
2. 进入“隐私与安全性”
3. 打开“完全磁盘访问权限”
4. 使用应用内的“显示应用位置”定位当前正在运行的 `DiskHog.app`，在系统设置中点击 `+` 添加它
5. 打开 DiskHog 的授权开关
6. 若系统提示退出并重新打开应用，先按提示操作；否则返回应用并点击“检查权限”，或直接重新激活应用

## 权限检测日志

在 Debug 构建中，权限检测会输出详细日志。例如：

```text
[时间] [DEBUG] 开始检测完全磁盘访问权限...
[时间] [DEBUG] 用户主目录: /Users/xxx
[时间] [DEBUG] 检查 TCC.db: /Users/xxx/Library/Application Support/com.apple.TCC/TCC.db
[时间] [INFO] ✅ 检测到完全磁盘访问权限 (TCC.db 可读)
```

如果 TCC 数据库不可读，应用会继续尝试访问 Safari、Mail、Messages 目录。

## 使用测试脚本

从仓库根目录运行：

```bash
./DiskHog/scripts/test-permission-detection.sh
```

脚本会检查：
- `TCC.db` 是否可读
- 典型受保护目录是否可访问

脚本检查的是运行它的终端或宿主进程的访问条件，不能据此认定 `DiskHog.app` 已获授权。应用的实际权限仍需在真实运行时验证，参见[分发模型与权限](./SANDBOX_AND_PERMISSIONS.md)。

## 常见问题

### 已授权但应用仍显示未授权

优先检查：
1. 是否授权给了当前运行的 `DiskHog.app`
2. 是否完全退出并重新打开过应用
3. 应用日志里检测到的主目录是否为真实用户目录

同名的旧构建授权条目不能证明当前构建已获授权。引导中的“显示应用位置”使用当前进程的 `Bundle.main.bundleURL`，便于选择准确的构建。

### 返回应用后界面没有刷新

应用已经在激活时重新检查权限。若仍未刷新：
1. 完全退出 DiskHog
2. 重新打开
3. 再次观察日志

### 所有检测方法都失败

通常意味着：
- 没有授予完全磁盘访问权限
- 授权对象不是当前构建产物
- 系统权限状态还未刷新

建议：
1. 在系统设置中移除旧授权
2. 重新添加当前 `DiskHog.app`
3. 重启应用

## 代码位置

- 权限检测：[PermissionManager.swift](../DiskHog/Services/PermissionManager.swift)
- 首次引导：[WelcomeView.swift](../DiskHog/Views/WelcomeView.swift)
- 权限状态：[ContentViewModel.swift](../DiskHog/ViewModels/ContentViewModel.swift)
- 应用激活时刷新权限：[ContentView.swift](../DiskHog/Views/ContentView.swift)

## 参考资料

- [Full Disk Access Guide](https://support.apple.com/guide/mac-help/allow-access-to-system-files-mh15217/mac)
- [Apple Transparency, Consent, and Control](https://developer.apple.com/documentation/bundleresources/entitlements/com_apple_security_personal-information_location)
