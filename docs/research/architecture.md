# 磁盘分析产品的技术架构与功能取舍

[返回总览](README.md) · [官方资料与版本](sources.md) · [DiskHog 功能记录](feature-priorities.md)

假设某个项目构建前后都占 20 GB，其中一个子目录增加 4 GB，另一个减少 4 GB。只记总量会得到「没有变化」。记录目录树能解释两边的变化，采集到项目清单才能进一步解释归属。要判断磁盘会不会满，还得另看卷的可用空间。下面按这些问题选择数据结构，产品名链接到具体代码证据。

## 14 个项目如何组织数据

| 产品 | 主要技术与入口 | 输入和处理方式 | 交给用户的结果 | 适合借鉴的设计及代价 |
| --- | --- | --- | --- | --- |
| [diskus](009-diskus.md) | [Rust、Rayon、Crossbeam](https://github.com/sharkdp/diskus/blob/90196e950017d25b2940e8e0fda51a321ca66e1a/Cargo.toml) | 并行读元数据，通道汇总大小和错误 | 一次总量 | 不保留浏览树，无法在事后展开原因 |
| [dust](002-dust.md) | [Rust、Rayon](https://github.com/bootandy/dust/blob/09f8f43d21d5706baa62375c966fbe33c29a38f1/Cargo.toml) | 构树、处理重复 inode、按堆挑选大项 | 有行数预算的树或 JSON | 有限屏幕优先显示大分支，序列化展示结果可能丢明细 |
| [godu](012-godu.md) | [Go、tcell](https://github.com/viktomas/godu/blob/c465a3f13e423987d67dcfc4cf066e8b59f0c106/go.mod) | 先汇总，再按大小剪枝 | 交互标记的路径 | 清单可交给其他工具，阈值不减少扫描工作 |
| [diskonaut](005-diskonaut.md) | [Rust、jwalk、tui](https://github.com/imsnif/diskonaut/blob/65cd829069e275dc8a3e4493d0da7f8f08055d82/Cargo.toml) | 扫描指令流更新内存树 | 可导航的终端矩形 | 早期结果可浏览，布局会随分母变化 |
| [Space Radar](008-space-radar.md) | [JavaScript、Electron](https://github.com/zz85/space-radar/blob/af98733de83cc035720c0a7ce83176ea1138c539/package.json) | Electron 后台扫描或解析 du 文件 | 多种图形共享路径层级 | 可离线查看远端报告，需要确认单位和采集范围 |
| [SquirrelDisk](007-squirreldisk.md) | [Rust、eframe](https://github.com/adileo/squirreldisk/blob/d771c1034af4abf4d7567368a83e566156255111/Cargo.toml) | 广度优先扫描，紧凑树折叠小项，接入远端源 | 实时图、收集区、副本组 | 延迟展开节约内存，重读时现场可能已变 |
| [Duc](011-duc.md) | [C、libduc](https://github.com/zevv/duc/blob/c42b0382f17b65a9b1a98fde384d1abb6de677e3/src/duc/main.c) | 目录累计值和条目缓冲写数据库 | 多种客户端反复查询 | 读写分离，另需设计历史版本和对齐规则 |
| [gdu](004-gdu.md) | [Go、tview](https://github.com/dundee/gdu/blob/03b102fb7461a02ec80d042515243ac27f188d46/go.mod) | 会话持有树，JSON 或数据库保存，异步分类 | 终端与网页复用一次分析 | 需同时保存完成状态、读取错误和分类对应的版本 |
| [dua-cli](003-dua-cli.md) | [Rust、dua-core、Ratatui](https://github.com/Byron/dua-cli/blob/9168551ae9dd552482441b9857893b358e1dac1e/Cargo.toml) | 遍历编码成快照，两份记录流式比较 | 路径差分、增删摘要、火焰图 | 减少比较过程的常驻内存，依赖根路径及顺序一致 |
| [MacDirStat](013-macdirstat.md) | [SwiftUI、AppKit](https://github.com/Ti-03/MacDirStat/blob/077ae52dc2f6279cf383439174d307da4337ccfd/Sources/ViewModels/ScanViewModel.swift) | 批量枚举、扁平节点数组、归档后按相对路径索引 | 现场树、只读旧树、变化列表 | 能处理折叠和类型替换，需容纳两侧索引 |
| [Kondo](006-kondo.md) | [Rust、Bevy 图形前端](https://github.com/tbillington/kondo/blob/1d351ca80b3d3adfad9bbe7db872c27359190210/kondo-ui/Cargo.toml) | 项目标志文件映射产物目录 | 项目、活动时间、候选清单 | 规则易解释，首次命中后可能遗漏内层工程 |
| [Mole](001-mole.md) | [Shell、Go](https://github.com/tw93/Mole/blob/f91c45b48c39bc6fbe66890117a6baa683be0a1c/go.mod) | Shell 分派维护任务，Go 分析器保留测量状态 | 使用量、预览、操作记录 | 每类操作有独立的确认与恢复边界 |
| [ClearDisk](010-cleardisk.md) | [SwiftUI、AppKit、Combine](https://github.com/bysiber/cleardisk/blob/fb5429c4f8a2ee37340840150153a08e074fdff8/Sources/ClearDisk/ClearDiskApp.swift) | 容量轮询、周期缓存扫描、按需位置扫描 | 压力提醒、耗尽估计、项目摘要 | 轻重任务分开，首尾斜率对观察窗口敏感 |
| [SDTally](014-sdtally.md) | [SwiftUI、Rust CLI](https://github.com/guiselig/sdtally/blob/128f8cf76ebdb6dc267f86235056026553b7ec2f/app/Sources/SDTally/Executor.swift) | Rust 采集，SwiftUI 管理分层历史，目录事件驱动重读 | 未解释量、应用依据、变化模式 | 热门目录按小时抽样，缺席不能当零 |

## DiskHog 现有数据流

下图描述当前生产路径。分析窗口的固定起点、每日自动基线和最新手动结果各有独立用途。[运行说明](../../DiskHog/docs/DAILY_RECORDING.md)

```mermaid
flowchart TD
    A["应用启动、唤醒、日期变化"] --> B["SnapshotScheduler 统一调度"]
    C["用户手动扫描"] --> B
    B --> D["UsageCaptureService 按根采集"]
    D --> E["DiskScanService 计量与目录汇总"]
    E --> F{"覆盖完整且任务有效？"}
    F -->|否| G["终止本次写入，保留原基线"]
    F -->|是| H["DiskSnapshot 与 UsageAnalysis"]
    H --> I["StorageService 本地 JSON"]
    I --> J["每日首份自动基线"]
    I --> K["最新手动结果"]
    J --> L["SpaceInsightsCoordinator 加载所需记录"]
    K --> L
    L --> M["固定起点或选取可比历史"]
    M --> N["SpaceAttributionEngine 生成归属与目录变化"]
    N --> O["概览、路径复核、CSV"]
    J --> P["相邻自动记录触发增长提醒"]
    L --> Q["卷可用空间序列估算余量"]
```

| 决策点 | 当前边界 | 开发从哪里读起 |
| --- | --- | --- |
| 谁能写历史 | 菜单栏与分析窗口共享一个调度器。自动记录要求权限和当日尚无基线。取消、不完整或跨日的任务不能入库 | [入口](../../DiskHog/DiskHog/DiskHogApp.swift) · [调度](../../DiskHog/DiskHog/Services/SnapshotScheduler.swift) · [采集](../../DiskHog/DiskHog/Services/UsageAnalysisService.swift) |
| 总量表示什么 | 默认当前用户主目录和 `/Applications`，另可加入系统 `/Library` 及本用户 Darwin 缓存和临时目录。按文件分配块计量，不抵扣所有共享块 | [扫描器](../../DiskHog/DiskHog/Services/DiskScanService.swift) · [范围与计量](../../DiskHog/docs/DAILY_RECORDING.md#scope-and-measurement) |
| 为何有的目录缺少旧值 | 根下五层保留明细，大目录热点可继续到八层，更深内容参与总量。深层旧值缺失时，不能推断为零 | [历史取值与目录树](../../DiskHog/DiskHog/Services/SpaceAttributionEngine.swift) · [按需读取](../../DiskHog/DiskHog/Services/StorageService.swift) |
| 选择哪一天 | 比较要求版本、卷、范围和计量签名相同。上次记录可能早于昨天。固定起点失效时不改用别的日期 | [可比性](../../DiskHog/DiskHog/Models/UsageAnalysis.swift) · [日期与固定起点](../../DiskHog/DiskHog/Models/SpaceAttribution.swift) |
| 如何解释归属 | 规则为路径分配应用、工具链等归属，父子树避免重复认领。路径关联不能证明写入进程，改名也可能表现为一删一增 | [分类规则](../../DiskHog/DiskHog/Services/SpaceAttributionRules.swift) · [报告生成](../../DiskHog/DiskHog/Services/SpaceAttributionEngine.swift) |
| 哪些结果能触发提醒 | 只检查刚保存的自动记录和紧邻的上一份自动记录。按目标阈值判断，对已提醒的快照去重。手动比较不触发 | [增长提醒](../../DiskHog/DiskHog/Services/GrowthAlerts.swift) · [CSV](../../DiskHog/DiskHog/Models/GrowthCSV.swift) |

## 同样叫「增长」，算法回答的问题不同

| 问题 | 数据与算法 | 什么时候应保留不确定性 |
| --- | --- | --- |
| 这两次差多少 | [MacDirStat](013-macdirstat.md) 按相对路径比较，[dua-cli](003-dua-cli.md) 流式读取归档。[DiskHog](../../DiskHog/DiskHog/Models/SpaceAttribution.swift) 按选中的可比记录计算 | 两侧粒度不同只能比较共同层级。起点为零没有有限增长率 |
| 增长集中在哪一次 | [SDTally](014-sdtally.md) 至少 6 点跨 24 小时，取最大的一组正增量看集中度。[DiskHog](../../DiskHog/DiskHog/Models/SpaceAttribution.swift) 看连续 4 至 7 日，净增至少 50 MiB 且最大一步占全部正增长至少 70% 时判突增 | SDTally 榜外缺测。DiskHog 缺少足够连续记录时不判。两者都只能报告采样区间 |
| 空间还能用多久 | [ClearDisk](010-cleardisk.md) 用已用量首尾速度估算到满盘。[DiskHog](../../DiskHog/DiskHog/Models/CapacityForecast.swift) 用近 14 天同卷可用量做最小二乘拟合，按最新实测余量推到用户阈值 | DiskHog 至少需 8 点跨 7 天，检查间隔、异常跳变、近期方向及拟合质量。超出 14 天预测范围不报精确天数 |

举例，六次等间隔的每日读数为 1、2、3、3、3、3 GB。SDTally 最大一步贡献一半正增长，按它的集中度规则归入持续增长。DiskHog 同时看每一步是否达到 5 MiB，后三步为零，归入波动。设计筛选按钮时应让用户看到依据和原始曲线，不能直接移植另一个产品的标签。

## 如果继续开发，先验证什么

下面是候选设计，未计入[已接入功能](feature-priorities.md)。建议先做前两项，它们直接改善现有对比页的解释能力，无需提高后台扫描频率。

| 候选与参考 | 数据依赖和改动位置 | 最小验收场景 |
| --- | --- | --- |
| 已知增减分列，参考 dua-cli、MacDirStat | 在目录报告里只取同层、两侧可比较的子项，正负分别汇总。父项净变化减去这些子项净变化，剩余差额单列，不猜测其来源 | 父级不变，A 增 4 GB、B 减 4 GB。两项都可见，筛掉 B 仍能解释完整净值。明细不足时不声称掌握所有写入和删除 |
| 趋势依据和归属来源，参考 SDTally、Mole | 复用近期样本数、峰值区间和已有匹配理由。区分时间点缺测、旧快照未展开和本次扫描失败。历史未存原因时显示未知 | 同一应用两个关联目录，其中一个深层目录旧值缺失。展示已知变化和证据不足项，不给后者计算百分比 |
| 分享前预览与名称替换，参考 SDTally、godu | 在 GrowthCSV 输出前处理对象名、用户目录和扫描根，使用一份导出内稳定的替代名。保留原有表格转义和数字列，不改本地历史 | 两个同名项目来自不同路径，导出仍可区分。核对日期、行数、排序和净值均未改变，原始用户名不出现在文件内 |
| 跨重启的只读起点，参考 MacDirStat、gdu | 需要新增版本化归档、读取校验、保留期限和独立入口。读取后复用可比性判断，不混入自动历史和提醒 | 重启后可比较同一根。损坏、异卷或旧逻辑长度文件不触发差分，也不改变当天基线 |
| 共享块解释，参考 gdu、dua-cli | 需要新采集能力和独立计量签名。先以单个热点做按需诊断，不能直接改历史分配量字段 | 测试稀疏文件、硬链接、部分共享克隆、仅云端占位和不支持该属性的卷。无法取得私有量时明确显示未知 |

建议用[增长分析](../../DiskHog/DiskHogTests/GrowthAnalysisTests.swift)、[导出](../../DiskHog/DiskHogTests/GrowthExportTests.swift)、[存储](../../DiskHog/DiskHogTests/StorageServiceTests.swift)、[提醒](../../DiskHog/DiskHogTests/GrowthAlertTests.swift)和[预测](../../DiskHog/DiskHogTests/CapacityForecastTests.swift)作为后续测试入口。真实权限、共享块和可回收空间还需要在目标卷上单独验证。
