# DiskHog 同类产品调研

要设计「磁盘为什么变满了」，建议先读 [SDTally](014-sdtally.md) 的采样和应用归属、[MacDirStat](013-macdirstat.md) 的目录差分、[dua-cli](003-dua-cli.md) 的离线比较，再看 [ClearDisk](010-cleardisk.md) 如何估算耗尽时间。这四款产品分别解释持续变化、单次操作、离线复核和容量压力。

| 阅读目的 | 从这里开始 |
| --- | --- |
| 确认某个产品的具体操作和限制 | 下表的产品名链接到单篇，包含工作流、数据流、失败边界和可验证的借鉴建议 |
| 找原始依据 | [14 款产品的官方资料与固定版本](sources.md)，含命令手册、Wiki、架构决策和源码 |
| 决定下一步做什么 | [技术架构与功能取舍](architecture.md)，含 DiskHog 现有数据流、算法算例、改动位置和验收场景 |
| 核对之前做过什么 | [已接入的七项功能、增长模式与固定起点](feature-priorities.md) |

## 样本与排名口径

以支持 macOS、在 GitHub 公开、可分析本地磁盘占用或增长为纳入条件，每个仓库至少 100 stars。沿用上一轮合格样本，并围绕 `macOS disk usage history`、`compare scans`、`disk space visualizer` 和开发项目占用补查。排名仅在本次样本内比较。

Stars 于 2026-12-11 晚间（洛杉矶）逐库读取 GitHub API 的 `stargazers_count`，降序编号。2026-12-12 在同一批提交上补查官方文档和源码，保留原始排名。单篇将官方描述、实现细节和对 DiskHog 的建议分开。未安装运行竞品，固定提交可能含尚未发行的功能。

## 横向功能对照

| 排名 | 产品 | Stars | 主要用途 | 分析粒度 | 时间维度 | 定位后的操作 |
| ---: | --- | ---: | --- | --- | --- | --- |
| 001 | [Mole](001-mole.md) | 77,889 | Mac 维护与清理 | 路径、文件、应用残留 | 单次占用 JSON、清理日志 | 筛选、多选、预览、清理 |
| 002 | [dust](002-dust.md) | 12,886 | 终端占用速览 | 文件、目录、文件类型 | 单次树形报告，可输出 JSON | 限制深度、条数或文件类型 |
| 003 | [dua-cli](003-dua-cli.md) | 6,657 | 终端分析、差分与产物清理 | 目录、构建产物、APFS 克隆 | 快照导出、重放和离线差分 | 标记候选、删除、导出火焰图 |
| 004 | [gdu](004-gdu.md) | 6,271 | 交互式占用分析 | 文件、目录、多个扫描根 | JSON 或数据库重开结果 | 终端或网页下钻、移入废纸篓 |
| 005 | [diskonaut](005-diskonaut.md) | 3,171 | 终端矩形树图 | 路径下的文件和目录 | 内存索引、已删除项累计大小 | 下钻、删除、查看累计值 |
| 006 | [Kondo](006-kondo.md) | 2,620 | 开发项目清理 | 项目及其构建产物 | 按项目最近修改时间筛选 | 确认并清理产物 |
| 007 | [SquirrelDisk](007-squirreldisk.md) | 2,566 | 桌面磁盘可视化 | 本地目录、SSH、云存储 | 实时更新图形、单次 JSON | 收集、比对副本、复制或删除 |
| 008 | [Space Radar](008-space-radar.md) | 1,450 | 桌面空间可视化 | 文件、目录、空闲空间 | 扫描中预览、可读入 du 输出 | 切换图形、暂停扫描、下钻 |
| 009 | [diskus](009-diskus.md) | 1,274 | 终端快速测量 | 一个或多个路径的合计 | 一次运行的总量 | 核对占用与逻辑大小 |
| 010 | [ClearDisk](010-cleardisk.md) | 773 | Mac 菜单栏缓存监测 | 开发缓存、项目产物、按需卷扫描 | 90 天整盘趋势、容量预测 | 容量告警、风险提示、移入废纸篓 |
| 011 | [Duc](011-duc.md) | 722 | 磁盘索引与查询 | 文件系统内的目录累计大小 | 持久索引供后续查询 | 查询目录、生成图形 |
| 012 | [godu](012-godu.md) | 601 | 终端大文件筛选 | 大文件及其所在目录 | 本次扫描、手动标记 | 输出所选路径供后续处理 |
| 013 | [MacDirStat](013-macdirstat.md) | 183 | 原生 Mac 扫描与快照比较 | 文件、目录、重复项 | 手动保存扫描、两次扫描差分 | 下钻、导出 CSV、核对重复项 |
| 014 | [SDTally](014-sdtally.md) | 112 | Mac 系统数据归因与增长分析 | 卷、应用归属、目录 | 保存测量、大目录小时样本及 GB/日 | 解释未测空间、阈值提醒、导出 |
| 参照 | DiskHog | — | Mac 菜单栏增长分析 | 应用、工具链、目录 | 90 天每日基线、自选日期或固定起点 | 增长提醒、余量预测、Finder 复核、CSV |

## 同一问题，各产品怎样回答

- **上周哪个目录变大了？** SDTally 根据小时样本估计目录增长速度，MacDirStat 对比当前与手动保存的扫描，dua-cli 可直接比较两份遍历文件。ClearDisk 用长期容量趋势预测磁盘何时会满。DiskHog 的切入点是自动建立每日基线，再把分散路径的增量归到同一应用。
- **现在最大的分支在哪里？** diskus 快速核对一个已知目录的总量，dust 在终端显示层级和占比，diskonaut、SquirrelDisk 和 Space Radar 适合沿图形下钻。gdu 可以重新打开扫描文件，Duc 则把目录总量建成可反复查询的索引。
- **哪些占用值得处理？** Kondo 与 dua-cli 从项目结构识别构建产物，ClearDisk 解释清理开发缓存的代价，Mole 串起浏览与清理。godu 先把人工选中的路径输出，SquirrelDisk 允许集中核对后再处理。DiskHog 已支持在 Finder 核对目录，后续可以把多处待核对路径集中起来。

## 容易混淆的三组读数

- **占比**　[dust](002-dust.md) 的条形以展示树根为分母，[diskonaut](005-diskonaut.md) 在当前目录内分配面积。DiskHog 显示占父目录的比例。
- **历史**　[Mole](001-mole.md) 的操作日志回答执行过什么，[gdu](004-gdu.md) 和 [Duc](011-duc.md) 允许复查某次扫描。需要还原任意一周的变化时，还要有那段时间的可比记录。
- **回收**　[ClearDisk](010-cleardisk.md) 区分移入与清空废纸篓，[gdu](004-gdu.md) 可尝试读取独占字节。目录减少量、独占量与卷可用空间变化可能各不相同。

## DiskHog 的比较基准

生产扫描默认覆盖当前用户主目录（含隐藏项和个人 Library）及 `/Applications`。设置可另行纳入系统 `/Library` 和当前用户的 Darwin 缓存、临时目录。当前记录按已分配空间计量，比较时要求计量口径兼容。[扫描范围与计量](../../DiskHog/docs/DAILY_RECORDING.md) · [扫描实现](../../DiskHog/DiskHog/Services/UsageAnalysisService.swift)

完整扫描形成历史记录，每日自动基线与手动结果分别处理，本地保留 90 天。分析页按路径与包标识合并同一应用的关联目录，并允许逐层查看目录增减。这里的应用归属来自静态规则。[快照调度](../../DiskHog/DiskHog/Services/SnapshotScheduler.swift) · [归属规则](../../DiskHog/DiskHog/Services/SpaceAttributionRules.swift) · [目录变化视图](../../DiskHog/DiskHog/Views/GrowthDirectoryBrowserView.swift)
