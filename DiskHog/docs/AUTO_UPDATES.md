# 签名打包与应用内更新

2026-10-26：1.1.0（build 2）已[正式发布](https://github.com/naijoug/diskhog/releases/tag/v1.1.0)。签名低版本验收副本到原始 1.1.0 包的真实安装、重启和历史保留已通过；发布后还通过生产 HTTPS 更新源重复完成了实际升级。详见[验收记录](validation/2026-10-26-live-upgrade.md)。1.0 用户仍需手动安装一次。

DiskHog 1.1.0 起使用固定版本 Sparkle 2.10.0，支持 macOS 13+。Swift Package 的版本与修订保存在 `DiskHog.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`。应用和更新 ZIP 均包含 arm64、x86_64。

## 用户体验

- 菜单栏中提供“检查更新…”和“自动检查更新”开关，未授予完全磁盘访问权限时也能使用。
- 默认每 6 小时自动检查；后台发现新版在菜单栏面板提示，不抢占其他应用焦点。
- 下载和安装使用 Sparkle 标准界面，用户确认后安装并重启；不静默安装或强制重启。
- 校验更新清单的 EdDSA 签名，并在解压前校验更新包；安装器还验证应用代码签名。
- 更新失败通过 Sparkle 显示错误，可重试。保留 `~/Library/Application Support/DiskHog/` 历史数据；更新时未完成的扫描不作为快照保存。
- XCTest、UI 测试、预览和启动 smoke 模式不创建 updater，不发更新请求、不改真实更新设置。
- 旧版 1.0 不含 updater，需手动安装一次新版。应将应用安装到 `/Applications`，不要从只读 DMG 中运行更新。

## 账号与密钥

Apple 签名与公证配置通过仓库外私有配置文件（`$APPLE_RELEASE_CONFIG`、`~/.config/naijoug/apple-release.env` 或本地未跟踪的 `scripts/release-config.local.sh`）加载，私钥与凭据仅保存在本机钥匙串：

- Developer ID Application 身份：`<Developer ID Team> (<TEAM_ID>)`（由外部私有配置、环境变量或本机钥匙串解析），私钥仍在本机钥匙串。
- 公证 profile：`<NOTARY_PROFILE>`（由外部私有配置或环境变量 `NOTARY_PROFILE` 提供），实际凭据保存在本机钥匙串。
- Sparkle 使用 **DiskHog 独立**的 EdDSA 密钥，钥匙串 account 为 `com.diskhog.DiskHog`，不复用 Tauri updater 密钥。
- `Info.plist` 仅包含公开 EdDSA 公钥。私钥不在仓库、产物、日志或 GitHub 客户端配置中。
- 发布目标固定为个人公开仓库 `naijoug/diskhog`。该仓库同时托管源码和发布产物。推送到 `main` 的提交公开可见，Release 草稿需单独发布后才会提供给普通用户。
- 公开配置在 `scripts/release-config.sh`，可由进程环境显式覆盖 Apple identity/profile。任何更换签名团队、公钥或发布源需按迁移流程处理，不能静默切换。

长期保管此更新密钥。若要迁移构建机器，在自己的安全环境使用 Sparkle `generate_keys --account com.diskhog.DiskHog -x <仓库外安全文件>` 导出，再在新机器导入。不要把导出内容放进命令参数、聊天或 Git。已有客户端信任的公钥不可随意替换。

## 一键构建候选

从仓库根目录运行：

```bash
./DiskHog/scripts/release.sh
```

流程：验证 Apple 身份、公证 profile 和 Sparkle 公钥 → 核对 Release 配置 → clean universal build → 逐层签名 Sparkle 辅助程序、框架和应用并检查团队/安全时间戳 → 隔离启动 smoke → 公证并装订 `.app` → 制作签名 DMG → 公证并装订 DMG → 制作包含已装订应用的 ZIP → 用官方 `generate_appcast` 生成签名清单 → 验证清单/ZIP 签名及版本/URL/长度/校验和。

候选位于 `DiskHog/dist/DiskHog-<版本>-<build>.<唯一后缀>/`，`DiskHog/dist/current` 仅在全部验证通过后指向新候选。公证提交与等待分开执行，先保存提交 ID，再开始轮询。Apple 返回的提交 ID/status/log 保留在 `DiskHog/build/notary-evidence/`。超时或未知状态不视为成功；用记录的 submission ID 查询后再处理，不公开未通过公证的文件。

普通本地打包仍可用 `./DiskHog/scripts/build-and-package.sh --yes`，但 ad-hoc 包不能用于正式分发或生成更新。`--updates` 必须与 `--notarize` 一起使用。正式模式拒绝跳过签名或启动验证。

DMG 默认不调用 Finder 自动化；希望布置图标时可设置 `CONFIGURE_DMG_FINDER=1`。

## 发布下一版

1. 修改 app target Debug/Release 的 `MARKETING_VERSION`（必须为 `X.Y.Z`）。`CFBundleVersion`（build 号）在构建时刻自动生成为 10 位本地时间戳 `YYMMDDHHmm`（年份取最后两位，如 `2612062321`），无需手动递增 `CURRENT_PROJECT_VERSION`；Info.plist 与 DMG/ZIP 文件名自动使用构建值。
2. 添加 `DiskHog/docs/releases/<版本>.md`，运行相关测试。
3. 执行 `./DiskHog/scripts/release.sh --draft`；或对已验证候选运行：

   ```bash
   python3 DiskHog/scripts/release-assets.py draft DiskHog/dist/current
   ```

4. 脚本确认 GitHub 登录为 `naijoug`、目标公开且可写，检查所有已有 stable build 编号。只创建或更新草稿，拒绝覆盖已公开同版本。文件先上传、更新清单最后上传。
5. 下载草稿验证安装及从上一版升级，再在 GitHub 公开 Release。普通客户端不能匿名读取草稿，因此草稿阶段的默认更新 URL 尚不可用。

更新源：`https://github.com/naijoug/diskhog/releases/latest/download/appcast.xml`。清单中的 ZIP 指向固定版本 URL，避免新旧清单与包混用。每份草稿包括 DMG、ZIP、appcast.xml、RELEASE_NOTES.md、release-metadata.json、SHA256SUMS。metadata 记录源码 commit、工作区是否有改动和实际输入文件哈希；不能把未提交构建冒充该 commit 的干净构建。

公开后不要改写包、清单或复用 build 编号。需要回退代码时发行一个更高版本号的修复版。恢复数据仍要保持快照格式兼容。

## 验证

```bash
python3 DiskHog/scripts/test-release-assets.py
xcodebuild test -project DiskHog/DiskHog.xcodeproj -scheme DiskHog \
  -destination 'platform=macOS' -only-testing:DiskHogTests/UpdateServiceTests
```

真实升级验收还需覆盖：无新版、有新版、坏清单/坏包签名、断网后重试、只读安装目录、空间不足、安装重启及历史快照保留。单元测试或签名检查不等于端到端替换应用验证。发布前仍需完成[分发清单](DISTRIBUTION_CHECKLIST.md)中的真实权限和文件系统验收。

官方依据：[Sparkle 接入](https://sparkle-project.org/documentation/)、[SwiftUI 接入](https://sparkle-project.org/documentation/programmatic-setup/)、[更新设置](https://sparkle-project.org/documentation/customization/)、[菜单栏温和提示](https://sparkle-project.org/documentation/gentle-reminders/)。
