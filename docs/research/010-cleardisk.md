# 010 · ClearDisk

样本排名第 10，773 stars（2026-12-11，洛杉矶）。主要用途为 Mac 菜单栏缓存监测。

[官方使用说明](https://github.com/bysiber/cleardisk/blob/fb5429c4f8a2ee37340840150153a08e074fdff8/README.md) · [源码树](https://github.com/bysiber/cleardisk/tree/fb5429c4f8a2ee37340840150153a08e074fdff8) · [资料索引](sources.md)

## 从发现问题到采取行动

1. 从菜单栏查看磁盘压力。项目说明每 5 分钟刷新可用容量，每 30 分钟扫描已知开发缓存，另有项目产物扫描入口。
2. 用近 90 天内最早和最新两次已用量计算日均增量，预测磁盘何时可能用满。Xcode DerivedData 可按项目拆分，缓存条目同时说明删除代价。
3. 用户可按风险挑选缓存移入废纸篓。界面分别记账已移入废纸篓的字节数和清空前后废纸篓目录减少的字节数。

## 菜单栏、项目清单和按需磁盘分析

- **常驻监测**　[应用入口](https://github.com/bysiber/cleardisk/blob/fb5429c4f8a2ee37340840150153a08e074fdff8/Sources/ClearDisk/ClearDiskApp.swift#L126)启动先读容量，用一个 5 分钟定时器调度。每逢第六次触发，有完全磁盘访问权限时刷新缓存等结果，未授权时仍只读容量。[告警](https://github.com/bysiber/cleardisk/blob/fb5429c4f8a2ee37340840150153a08e074fdff8/Sources/ClearDisk/DiskMonitor.swift#L412)按已用百分比触发 80% 和 90% 两档，回落到 75% 以下才重置。这样在 89% 和 91% 之间往返不会反复告警。
- **项目解释**　[DerivedData 拆分](https://github.com/bysiber/cleardisk/blob/fb5429c4f8a2ee37340840150153a08e074fdff8/Sources/ClearDisk/DiskMonitor.swift#L601)先读 `info.plist` 的 `WorkspacePath`，失败时尝试去掉目录名末尾的哈希段。跳过隐藏项和 ModuleCache，摘要取超过 1 MiB 的前五名，余下显示数量。名称回退可能误归属。
- **跨语言项目**　[项目扫描](https://github.com/bysiber/cleardisk/blob/fb5429c4f8a2ee37340840150153a08e074fdff8/Sources/ClearDisk/DiskMonitor.swift#L1296)允许同一目录命中多种工程标志，相同产物路径只保留一次，取首次命中的类型作标签。仅列超过 10 MiB 的目录。对 env、venv 和 .venv，另查 [环境标志文件](https://github.com/bysiber/cleardisk/blob/fb5429c4f8a2ee37340840150153a08e074fdff8/Sources/ClearDisk/DiskMonitor.swift#L1213) `pyvenv.cfg`，避免把同名用户目录当作可重建产物。
- **按需分析**　README 的已知路径清单适合描述定时扫描。[磁盘窗口入口](https://github.com/bysiber/cleardisk/blob/fb5429c4f8a2ee37340840150153a08e074fdff8/Sources/ClearDisk/ClearDiskApp.swift#L76)还接入[位置扫描与停止](https://github.com/bysiber/cleardisk/blob/fb5429c4f8a2ee37340840150153a08e074fdff8/Sources/ClearDisk/DiskSpaceWindow.swift#L297)，可选启动盘或外部卷，以及单独处理临时文件。[扫描适配层](https://github.com/bysiber/cleardisk/blob/fb5429c4f8a2ee37340840150153a08e074fdff8/Sources/DiskScannerCore/DiskScanner.swift#L509)连接[引入的 Radix 后端](https://github.com/bysiber/cleardisk/blob/fb5429c4f8a2ee37340840150153a08e074fdff8/Vendor/DiskScanBackend/UPSTREAM.md)，结果区分分配量和逻辑大小。

## 预测公式与失效条件

[历史写入和预测](https://github.com/bysiber/cleardisk/blob/fb5429c4f8a2ee37340840150153a08e074fdff8/Sources/ClearDisk/DiskMonitor.swift#L327)把时间戳与已用字节保存在 UserDefaults，相邻写入至少间隔一小时，保留近 90 天。至少有两个点且跨度达到一天才计算。README 使用 linear regression 一词，固定提交的计算只读取首尾值。

1. 日均增量 =（末次已用 − 首次已用）÷ 实际间隔天数。
2. 预计天数 =（总容量 − 当前已用）÷ 日均增量。增量非正或结果超过 365 天时隐藏，否则取整数部分，至少 1 天。
3. 例如 10 天里从 100 GB 变成 120 GB，剩 30 GB，结果为 15 天。即使第九天刚清过一次、最后一天又暴涨，首尾相同就会得到相同答案。

## 清理反馈能证明什么

[候选总量](https://github.com/bysiber/cleardisk/blob/fb5429c4f8a2ee37340840150153a08e074fdff8/Sources/ClearDisk/DiskMonitor.swift#L317)把需复核的项目产物与明确标为安全的缓存分开。普通项目[移动失败](https://github.com/bysiber/cleardisk/blob/fb5429c4f8a2ee37340840150153a08e074fdff8/Sources/ClearDisk/DiskMonitor.swift#L1019)不会退回永久删除。另行[清空用户废纸篓](https://github.com/bysiber/cleardisk/blob/fb5429c4f8a2ee37340840150153a08e074fdff8/Sources/ClearDisk/DiskMonitor.swift#L1109)时，记账量是操作前后该目录大小之差，最低为零。[目录估算](https://github.com/bysiber/cleardisk/blob/fb5429c4f8a2ee37340840150153a08e074fdff8/Sources/ClearDisk/DiskMonitor.swift#L1454)还会把文件分配量按硬链接数分摊。快照或共享块仍可能占用空间，不能把这个数字写成卷可用空间实测增量。

**对 DiskHog 的建议**　沿用[现有预测](../../DiskHog/DiskHog/Models/CapacityForecast.swift)以同卷可用量估算到达余量阈值的时间。可借鉴告警重置策略，分别测试短时反复越线和清理后再次越线。官方还提供[使用指南目录](https://github.com/bysiber/cleardisk/tree/fb5429c4f8a2ee37340840150153a08e074fdff8/docs/blog)和[更新日志](https://github.com/bysiber/cleardisk/blob/fb5429c4f8a2ee37340840150153a08e074fdff8/CHANGELOG.md)。

## 与 DiskHog 的异同

两者都有菜单栏和历史数据。ClearDisk 把整盘趋势与已知缓存清单结合，便于回答“何时会满、现在能清哪些缓存”。DiskHog 可在两个观测日之间追查任意已记录目录或应用的净增长。

[项目仓库](https://github.com/bysiber/cleardisk) · [GitHub stars 数据入口](https://api.github.com/repos/bysiber/cleardisk) · [返回横向对照](README.md)
