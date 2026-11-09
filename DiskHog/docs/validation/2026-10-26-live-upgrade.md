# 2026-10-26：真实升级验收与 1.1.0 正式发布

**结果：升级验收通过，GitHub v1.1.0 已正式发布为最新稳定版，公开自动更新源已验证可用。**

- 发布页面：https://github.com/naijoug/diskhog/releases/tag/v1.1.0
- 发布时刻：2026-10-26 20:59:47 America/Los_Angeles（2026-10-27 03:59:47 UTC）。
- 更新清单：https://github.com/naijoug/diskhog/releases/latest/download/appcast.xml
- 版本：1.1.0，build 2；未改写、重新打包或替换 10 月 21 日草稿的六个附件。
- 匿名下载的 ZIP SHA-256：`22f8ec638160f3a8479ddc4987175ccb30545626b2ac75c0c781e6ffc5913294`。
- 匿名下载的 appcast SHA-256：`6eeaaeab5a0cac55f9ee9eb0a7dbf6619f8923d0eb08a7ecae9daa90be936f6d`。

## 验收方式与边界

旧版 1.0 没有更新器，无法进行应用内升级。此次使用 **1.0.99（build 1）签名验收副本**：从已审核 1.1.0 包复制，仅下调版本号、隔离更新偏好域、关闭该副本的自动检查，再用同一 Developer ID 重新签名。这不是历史公开版本，不对外分发。

使用 Sparkle 2.10.0 官方 `sparkle-cli` 源码，链接候选使用的官方二进制框架，执行真实下载、验签、解压、安装替换、终止及重启。没有模拟安装结果、替换 updater 或关闭任何签名检查。官方源码修订为 `eef1a539a373c1f1a320624b1130fc5de7b2e100`。CLI 自动确认安装用于可重复验收；此次不宣称重新完成了标准更新对话框的逐按钮 UI 验收。

测试仅安装到专用临时路径，不替换 `/Applications` 中的应用。历史验证在实际 Application Support 目录临时创建一份唯一命名、排他写入的有效快照，升级前后按文件字节与生产 `StorageService` 解码结果核对，然后仅在哈希匹配时删除该夹具。运行时原有 JSON 文件为 0；不能将此结果描述为真实多年历史或复杂迁移测试。

期间工作区出现另一组正在开发的扫描/统计改动。本次没有重新构建发布包，历史读取探针取自基础提交 `9989173`，并逐文件匹配 10 月 21 日产物对应的源码哈希。后续未发布功能未进入此次 1.1.0。

环境：macOS 26.5.2 (25F84)、Apple Silicon、Xcode 26.6 (17F113)。

## 实际结果

| 验收项 | 证据与结果 |
| --- | --- |
| 草稿一致性 | 下载六个附件验证 SHA256SUMS；发布前回读所有 asset digest，均与已验收附件一致 |
| 发现新版本 | 1.0.99 探测 1.1.0，Sparkle CLI 返回 0 |
| 坏清单 | 修改签名覆盖的版本号，返回 Sparkle 错误 1000，旧应用保持 build 1 |
| 下载失败 | 实际 HTTP 请求 `/retry.zip` 返回 404，Sparkle 错误 2001，旧应用保持 build 1 |
| 坏更新包 | 修改 ZIP 字节，Sparkle 错误 4005，旧应用保持 build 1 |
| 下载恢复后重试 | 同一路径恢复原始 ZIP，真实下载、解压、安装完成 |
| 实际重启 | 发布前测试 PID `83587 → 83598`；新进程来自同一临时安装路径，版本 1.1.0/build 2 |
| 安装内容 | 逐文件 SHA-256 和符号链接比较，安装后的整个 bundle 与原始 ZIP 解压内容一致 |
| 签名与公证 | 更新后的 bundle 严格 codesign、stapler validate 和 Gatekeeper Notarized Developer ID 均通过 |
| 历史保留 | 快照字节哈希不变，匹配候选版本的生产 StorageService 仍可加载相同 ID 和统计值 |
| 已是最新版 | 同一清单再次检查返回 4，日志明确 No new update available |
| 只读安装位置 | 挂载专用只读 DMG；在请求下载前拒绝更新，返回 3，旧版本仍为 build 1，无权限提升 |
| 公开源匿名访问 | 不带 GitHub 凭据下载 latest/appcast.xml 与固定版本 ZIP；哈希与原草稿一致，清单签名有效 |
| **公开源实际升级** | **无 feed override、无 GitHub 凭据**，从应用原 SUFeedURL 完成实际升级；PID `85014 → 85038`，安装 bundle 与发布 ZIP 完全相同；再次探测返回 4 |
| GitHub 发布状态 | 匿名 API `/releases/latest` 返回 v1.1.0，draft=false、prerelease=false |

发布前故障测试使用回环 HTTP 服务和重新签名的本地清单，以便在草稿不公开时测试；更新 ZIP 始终为原始草稿字节。发布后测试直接使用客户端原生产 HTTPS 地址，未修改清单或下载地址。

## 重现与证据

```bash
# 显式执行会启动临时应用，并短暂创建/清理一份唯一历史夹具。
./DiskHog/scripts/acceptance/verify-1.1.0.sh /path/to/downloaded-v1.1.0-assets
```

[入口脚本](../../scripts/acceptance/verify-1.1.0.sh)、[验收逻辑](../../scripts/acceptance/live-upgrade.py)、[进程及历史探针](../../scripts/acceptance/UpgradeProbe.swift)。入口脚本固定 1.1.0 原包哈希、Sparkle 修订和存储源码哈希，不能用于将其他工作区内容冒充本次候选。

- [完整结构化结果](2026-10-26-live-upgrade/results.json)
- [真实 HTTP 请求记录](2026-10-26-live-upgrade/http-requests.log)
- [重试安装日志](2026-10-26-live-upgrade/retry-install.log)
- [历史读取日志](2026-10-26-live-upgrade/history-after.log)
- [只读目录处理](2026-10-26-live-upgrade/readonly.log)
- [公开源真实升级结果](2026-10-26-live-upgrade/public-install-result.json)
- [公开源实际安装日志](2026-10-26-live-upgrade/public-install.log)
- [发布状态](2026-10-26-live-upgrade/public-release.json)
- [发布附件哈希](2026-10-26-live-upgrade/release-SHA256SUMS)
- [验收证据哈希](2026-10-26-live-upgrade/evidence-sha256.txt)

准备过程中修正了测试器的 `--probe` 与 `--check-immediately` 互斥参数；一次预跑的下载失败被前一安装器异步退出干扰，最终测试增加 HTTP 404 与具体签名错误断言、清理等待后重跑通过。此文仅以最终 run3 和公开源运行结果为通过依据。

## 未覆盖范围

此次完成实际更新链路及所列故障场景，未重新验证大目录扫描、真实 Full Disk Access 全流程、干净账户安装、旧 macOS、实体 Intel、磁盘空间耗尽、进程中断恢复或多年历史迁移。此前这些产品级限制不应因发布成功而改写为通过。原 1.0 用户仍需手动安装一次带更新器的版本。
