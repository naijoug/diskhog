# 分发模型与权限

## 当前模型

DiskHog 现在按 **直接发行的 macOS 工具** 设计，而不是 App Sandbox 模型。

这意味着：
- 应用不再依赖沙盒容器路径修正
- `FileManager.default.homeDirectoryForCurrentUser` 就是权限检测和扫描的基准目录
- 访问整盘数据依赖用户授予 **完全磁盘访问权限**

## 为什么这样做

DiskHog 的目标是扫描真实用户目录并分析大体量磁盘占用。对于这类工具：
- 仅靠用户选择文件夹的方式会限制扫描范围
- 沙盒 entitlement 无法直接覆盖整盘分析场景
- Full Disk Access 更符合工具类直接发行的使用方式

## 代码影响

当前实现中已经体现为：
- `DiskHog.entitlements` 不再启用 `com.apple.security.app-sandbox`
- `PermissionManager` 直接使用当前用户主目录进行权限检测
- 首次启动仍然保留 Full Disk Access 引导界面

## 仍然需要注意的事情

1. 直接发行并不等于自动获得权限  
   用户仍然必须在系统设置中授予完全磁盘访问权限。

2. 权限检测只是“是否具备完整扫描条件”的判断  
   实际扫描过程中仍可能遇到个别目录权限、损坏文件或系统保护路径异常。

3. 发布前必须做手工验证  
   尤其是：
   - 首次启动
   - 未授权状态
   - 已授权后返回应用
   - 大目录扫描

## 不再适用的旧结论

以下说法已经不再成立：
- “应用在沙盒中，所以需要绕开容器路径”
- “通过 `HOME` 环境变量获取真实用户目录来修复沙盒问题”
- “完全磁盘访问权限是沙盒内的例外路径访问方案”

这些内容仅适用于项目早期的沙盒方案，不适用于当前实现。

## 参考

- [Full Disk Access](https://support.apple.com/guide/mac-help/allow-access-to-system-files-mh15217/mac)
