# 013 · MacDirStat

样本排名第 13，183 stars（2026-12-11，洛杉矶）。主要用途为原生 Mac 扫描与快照比较。

[官方使用说明](https://github.com/Ti-03/MacDirStat/blob/077ae52dc2f6279cf383439174d307da4337ccfd/README.md) · [源码树](https://github.com/Ti-03/MacDirStat/tree/077ae52dc2f6279cf383439174d307da4337ccfd) · [资料索引](sources.md)

## 从发现问题到采取行动

1. 扫描任意文件夹，用旭日图和可排序的树形列表定位占用。依赖和缓存目录可折叠成一行，保留总大小及文件数。
2. 保存完成的扫描为 `.mdscan`，随后将当前扫描与保存的结果对比，区分新增、移除、增长和缩小。整棵新增或移除的目录可合并显示。
3. 可导出扫描 CSV；在当前扫描中还可按内容哈希寻找重复项，预估每组重复内容占用的空间。

## 一次安装前后的完整路径

1. 选根目录，设定隐藏项和排除项。扫描结束后在旭日图悬停定位，用可排序的树和文件类型列表核对。圆环的层数对应深度。[布局器](https://github.com/Ti-03/MacDirStat/blob/077ae52dc2f6279cf383439174d307da4337ccfd/Sources/Layout/TreemapLayout.swift#L15)会略过过细的弧，但保留它占用的角度，避免夸大邻项。
2. 安装前保存 `.mdscan`，安装后在当前扫描选 Compare With Saved Scan。重新打开归档是只读模式，禁用现场监听和删除。CSV 用于查看扫描行，归档用于恢复树。[状态切换、比较和 CSV](https://github.com/Ti-03/MacDirStat/blob/077ae52dc2f6279cf383439174d307da4337ccfd/Sources/ViewModels/ScanViewModel.swift#L1371)
3. 回到实时扫描才能处理副本或将条目移入废纸篓。[路径风险](https://github.com/Ti-03/MacDirStat/blob/077ae52dc2f6279cf383439174d307da4337ccfd/Sources/Safety/SafetyAnalyzer.swift)先判断关键位置。[文件监听](https://github.com/Ti-03/MacDirStat/blob/077ae52dc2f6279cf383439174d307da4337ccfd/Sources/Scanner/FileWatcher.swift)用 1.5 秒窗口合并批量变化，减少一次构建触发的大量更新。

## 从文件系统到只读归档

[批量枚举](https://github.com/Ti-03/MacDirStat/blob/077ae52dc2f6279cf383439174d307da4337ccfd/Sources/Scanner/BulkDirectoryEnumerator.swift)使用 `getattrlistbulk` 取元数据，回退路径用块数换算分配量。[主扫描](https://github.com/Ti-03/MacDirStat/blob/077ae52dc2f6279cf383439174d307da4337ccfd/Sources/Scanner/FileScanner.swift)与[目录摘要](https://github.com/Ti-03/MacDirStat/blob/077ae52dc2f6279cf383439174d307da4337ccfd/Sources/Scanner/AtomicDirectorySummary.swift#L43)共享设备号和 inode 去重集合。已知依赖目录或够深且小文件密集的目录可只保留深层总量和文件数。节省了节点内存，也失去逐文件复核能力。

[FileTree](https://github.com/Ti-03/MacDirStat/blob/077ae52dc2f6279cf383439174d307da4337ccfd/Sources/Model/FileTree.swift)用整数索引关联节点记录、父节点、子项起点、数量和索引数组。[归档](https://github.com/Ti-03/MacDirStat/blob/077ae52dc2f6279cf383439174d307da4337ccfd/Sources/Model/ScanArchive.swift)把拓扑和根路径、扫描时间、拒绝访问计数、应用版本写成带格式版本的 JSON。读回先[校验](https://github.com/Ti-03/MacDirStat/blob/077ae52dc2f6279cf383439174d307da4337ccfd/Sources/Model/ScanArchive.swift#L74)数组长度、索引范围、父子关系和可达性，再安装为只读树。拓扑有效无法证明扫描覆盖完整。

## 差分为什么不会重复报一整棵树

[比较算法](https://github.com/Ti-03/MacDirStat/blob/077ae52dc2f6279cf383439174d307da4337ccfd/Sources/Model/ScanComparison.swift#L43)分别遍历两棵树，按相对路径建索引，按变化绝对值降序输出。选基准时应先核对根和范围，相同相对路径不保证是同一文件。

| 前后场景 | 展示行为 |
| --- | --- |
| 新增一棵含千个文件的目录 | 只报最上层新增节点，整棵移除同理 |
| 普通目录中某文件变大 | 报文件变化，避免把每一层父级增量都算一次 |
| 一侧只有目录摘要，另一侧有明细 | 抑制无法比较的后代，比较两侧目录总量 |
| 同路径从文件变目录，大小相同 | 仍报 `replaced`。单纯改名则可能呈现一删一增 |

[副本检测](https://github.com/Ti-03/MacDirStat/blob/077ae52dc2f6279cf383439174d307da4337ccfd/Sources/Duplicates/DuplicateDetector.swift#L4)用分配量筛选 4 KiB 至 512 MiB 的非合成文件，先按大小分组，再比较开头 64 KiB，必要时计算全文件 SHA-256。并发上限为 8 且受处理器数限制。摘要内未展开的文件和范围外文件可能漏检，重复字节也不保证可全部回收。

**对 DiskHog 的建议**　已有窗口内固定起点。若支持跨重启复核，先定义可导入的只读基准、格式校验和可比性检查。用「旧扫描折叠了依赖目录、新扫描展开」验收，不应凭空出现千条新增。

查布局接口时注意版本差异。[指南签名](https://github.com/Ti-03/MacDirStat/blob/077ae52dc2f6279cf383439174d307da4337ccfd/guide/reference/treemap-layout.md#L8)仍用 `FSNode`，[当前 compute](https://github.com/Ti-03/MacDirStat/blob/077ae52dc2f6279cf383439174d307da4337ccfd/Sources/Layout/TreemapLayout.swift#L30)接收 [FileNode](https://github.com/Ti-03/MacDirStat/blob/077ae52dc2f6279cf383439174d307da4337ccfd/Sources/Model/FileNode.swift#L8)，即树与索引的组合。本文按后者描述界面读取路径。

建议依次阅读[第一次扫描](https://github.com/Ti-03/MacDirStat/blob/077ae52dc2f6279cf383439174d307da4337ccfd/guide/tutorial/first-scan.md)、[读图](https://github.com/Ti-03/MacDirStat/blob/077ae52dc2f6279cf383439174d307da4337ccfd/guide/how-to/read-the-treemap.md)、[布局](https://github.com/Ti-03/MacDirStat/blob/077ae52dc2f6279cf383439174d307da4337ccfd/guide/reference/treemap-layout.md)、[字节格式](https://github.com/Ti-03/MacDirStat/blob/077ae52dc2f6279cf383439174d307da4337ccfd/guide/reference/byte-formatter.md)和[架构决策](https://github.com/Ti-03/MacDirStat/tree/077ae52dc2f6279cf383439174d307da4337ccfd/docs/adr)。

## 与 DiskHog 的异同

两者均可直接回答“两次扫描之间哪里变大了”。MacDirStat 适合围绕一次安装或构建手动留存前后现场；DiskHog 的每日记录则允许事后选取基准日，并将多处路径合并到同一应用。

[项目仓库](https://github.com/Ti-03/MacDirStat) · [GitHub stars 数据入口](https://api.github.com/repos/Ti-03/MacDirStat) · [返回横向对照](README.md)
