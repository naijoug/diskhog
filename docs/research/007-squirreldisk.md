# 007 · SquirrelDisk

样本排名第 7，2,566 stars（2026-12-11，洛杉矶）。主要用途为桌面磁盘可视化。

[官方使用说明](https://github.com/adileo/squirreldisk/blob/d771c1034af4abf4d7567368a83e566156255111/README.md) · [源码树](https://github.com/adileo/squirreldisk/tree/d771c1034af4abf4d7567368a83e566156255111) · [资料索引](sources.md)

## 从发现问题到采取行动

1. 扫描时逐步绘制旭日图或矩形树图。点击图块进入子目录，侧栏按大小显示内容。也可从 Finder 对指定目录发起扫描。
2. 本地视图可随文件变化更新。项目说明区分本机实际占用与仅在云端的占位文件。此外可通过 SSH 或 rclone 分析远端存储。
3. 可从多个目录把候选项拖进收集区，一次核对后移入废纸篓、永久删除或复制到外接盘和云端。

## 位置、候选与副本是三种选择

| 入口 | 用户可以做什么 | 结果边界 |
| --- | --- | --- |
| 浏览当前目录 | 从 Finder 快速操作打开，悬停联动大小列表。点击扇区下钻，点中心退回，设置中切到矩形图 | 小文件可合并后再展开。切换图形仍是在看同一次扫描 |
| 跨目录收集 | 把图块或列表行拖入收集区，集中确认后复制、移入废纸篓或永久删除 | [路径分级](https://github.com/adileo/squirreldisk/blob/d771c1034af4abf4d7567368a83e566156255111/src/safety.rs#L154)区分禁止和需再确认的位置。收集、复制都不意味着原盘空间已释放 |
| 跨位置找副本 | [重复项界面](https://github.com/adileo/squirreldisk/blob/d771c1034af4abf4d7567368a83e566156255111/src/ui/dupes.rs)可组合本地、服务器和云端位置，不依赖名称相同 | 抽样指纹可能漏掉未采样区的差异，复核时应区分抽样与精确模式 |
| 无窗口检查 | `squirreldisk scan . --depth 2 --top 3` 输出层级摘要，也可用 `--json` | [CLI](https://github.com/adileo/squirreldisk/blob/d771c1034af4abf4d7567368a83e566156255111/src/cli.rs)默认每层展示前 20 项，`--top 0` 可取消这个限制。桌面应用已在运行时，命令可能直接复用现有扫描。 |

## 为什么图能边扫边长

[本地扫描](https://github.com/adileo/squirreldisk/blob/d771c1034af4abf4d7567368a83e566156255111/src/scan/local.rs)由 Rust 工作线程从广度优先队列取目录，短时加写锁更新共享树，浅层先出现。[紧凑树](https://github.com/adileo/squirreldisk/blob/d771c1034af4abf4d7567368a83e566156255111/src/tree.rs)用整数索引保存节点，把大量小文件收进可延迟展开的 `SmallFiles`。[系统适配](https://github.com/adileo/squirreldisk/blob/d771c1034af4abf4d7567368a83e566156255111/src/scan/platform.rs#L17)在 macOS 把无本地数据的占位文件记为 0，其余按块计量，并提供多硬链接的身份信息。

[本机监听](https://github.com/adileo/squirreldisk/blob/d771c1034af4abf4d7567368a83e566156255111/src/watch.rs)将变化路径传给应用。[远端入口](https://github.com/adileo/squirreldisk/blob/d771c1034af4abf4d7567368a83e566156255111/src/scan/remote.rs)可经 SSH 使用代理程序、find 或 du，云端经 rclone，再由[路径建树器](https://github.com/adileo/squirreldisk/blob/d771c1034af4abf4d7567368a83e566156255111/src/scan/pathtree.rs)重建层级。云端对象长度和本地占用不能直接相加解释为本机可用容量。

[重复检测](https://github.com/adileo/squirreldisk/blob/d771c1034af4abf4d7567368a83e566156255111/src/dupes/engine.rs)先按大小分桶，再比较首尾各 64 KiB。后续可分散采样约 2 MiB 或全量读取，云端可复用提供方哈希。详见[官方副本指南](https://www.squirreldisk.com/blog/find-duplicate-photos-and-videos)、[图形选择](https://www.squirreldisk.com/blog/treemap-vs-sunburst-disk-usage)和[操作保护](https://www.squirreldisk.com/blog/is-squirreldisk-safe)。

**对 DiskHog 的建议**　先做跨应用的只读复核清单。父目录和子目录同时选中时只计一份，Finder 已移走的路径标为失效，保留历史值和记录日期。实时重读结果不应覆盖历史证据。

## 与 DiskHog 的异同

两者都能从整体占用找到具体路径。SquirrelDisk 适合跨目录收集大文件并决定去向。DiskHog 适合先选历史日期，再查某个应用或目录的增长来自哪里。

[项目仓库](https://github.com/adileo/squirreldisk) · [GitHub stars 数据入口](https://api.github.com/repos/adileo/squirreldisk) · [返回横向对照](README.md)
