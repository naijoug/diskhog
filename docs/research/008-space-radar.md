# 008 · Space Radar

样本排名第 8，1,450 stars（2026-12-11，洛杉矶）。主要用途为桌面空间可视化。

[官方使用说明](https://github.com/zz85/space-radar/blob/af98733de83cc035720c0a7ce83176ea1138c539/README.md) · [源码树](https://github.com/zz85/space-radar/tree/af98733de83cc035720c0a7ce83176ea1138c539) · [资料索引](sources.md)

## 从发现问题到采取行动

1. 在 Mac 上扫描目录时即可预览结果，随时暂停或继续。面包屑保留当前浏览位置，可在系统文件管理器中打开对应路径。
2. 旭日图、矩形树图和火焰图从不同角度展示同一目录结构；旭日图还能显示空闲空间。
3. 可读入其他机器生成的 du 文本或压缩文件，使采集位置与查看位置分开。

## 同一份数据，三种读法

旭日图适合沿圆环向内追查某一分支，矩形树图适合同屏比较兄弟目录，火焰图适合看一条路径跨越多少层。面包屑记录当前位置，系统文件管理器承接路径核对。扫描时可看速度、计数和错误，暂停后检查已有结果，继续或取消。另有内存占用视图，应与文件系统占用分开理解。

| 数据入口 | 实现方式 | 何时会误读 |
| --- | --- | --- |
| Electron 本地扫描 | [主进程](https://github.com/zz85/space-radar/blob/af98733de83cc035720c0a7ce83176ea1138c539/app/main.js)管理窗口与 IPC，[扫描端](https://github.com/zz85/space-radar/blob/af98733de83cc035720c0a7ce83176ea1138c539/app/js/scanner.js)在后台响应扫描、暂停和取消。[目录遍历](https://github.com/zz85/space-radar/blob/af98733de83cc035720c0a7ce83176ea1138c539/app/js/du.js#L164)用设备号与 inode 辅助去重 | 进度里的累计值按块统计，文件节点取 `stat.size`。稀疏文件的图块大小可能和实占进度不同 |
| 外部报告 | 按 README 用 `du -ak` 生成文本，压缩文件须以 `.gz` 结尾。[导入器](https://github.com/zz85/space-radar/blob/af98733de83cc035720c0a7ce83176ea1138c539/app/js/duFromFile.js#L138)按行取数量乘 1024，再按路径建树 | 远端采集无需应用直接连接服务器。若报告单位不对，整棵树都会按错误倍数展示 |
| Electrobun 移植 | [Bun 入口](https://github.com/zz85/space-radar/blob/af98733de83cc035720c0a7ce83176ea1138c539/electrobun/src/bun/index.ts#L33)默认选 [SQLite 扫描器](https://github.com/zz85/space-radar/blob/af98733de83cc035720c0a7ce83176ea1138c539/electrobun/src/bun/scanner-sqlite.ts)，也能切换内存实现 | 两套前端有各自的功能进度。不能据此推断 Electron 发行包已有相同数据库功能 |

[原版架构图](https://github.com/zz85/space-radar/blob/af98733de83cc035720c0a7ce83176ea1138c539/docs/ARCHITECTURE.md)适合追踪主进程、可视化窗口和隐藏扫描窗口。[移植功能对照](https://github.com/zz85/space-radar/blob/af98733de83cc035720c0a7ce83176ea1138c539/electrobun/FEATURE-PARITY.md)列出了文件操作和平台能力的差异，[扫描方案记录](https://github.com/zz85/space-radar/blob/af98733de83cc035720c0a7ce83176ea1138c539/electrobun/SCANNER-ARCHITECTURE.md)解释了为何考虑进程内异步遍历及主动让出事件循环。

**对 DiskHog 的建议**　若做多视图，让树、图和路径栏共享选中的快照对和目录。测试时先下钻再切图，路径及数值保持不变。外来数据缺少单位、采集时间或完整性信息时仅供浏览。

## 与 DiskHog 的异同

Space Radar 适合回答“盘里最大的块在哪里”。DiskHog 的目录树还能显示同一路径跨期的净增减；若借鉴扫描预览，预览数据应与完整的历史记录分别呈现。

[项目仓库](https://github.com/zz85/space-radar) · [GitHub stars 数据入口](https://api.github.com/repos/zz85/space-radar) · [返回横向对照](README.md)
