# 012 · godu

样本排名第 12，601 stars（2026-12-11，洛杉矶）。主要用途为终端大文件筛选。

[官方使用说明](https://github.com/viktomas/godu/blob/c465a3f13e423987d67dcfc4cf066e8b59f0c106/README.md) · [源码树](https://github.com/viktomas/godu/tree/c465a3f13e423987d67dcfc4cf066e8b59f0c106) · [资料索引](sources.md)

## 从发现问题到采取行动

1. 指定目录开始扫描，可设置显示大小下限。阈值控制哪些结果进入列表，遍历本身仍需执行。
2. 可以用忽略文件按目录名排除整类路径，例如跳过多个项目中的依赖目录。
3. 在终端中标记候选，退出时输出路径清单。用户可以先复核，再交给其他命令处理。

## 标记清单怎样形成

1. `~/.goduignore` 每行写一个完整目录名。[名称匹配](https://github.com/viktomas/godu/blob/c465a3f13e423987d67dcfc4cf066e8b59f0c106/ignore.go#L37)针对各层同名目录，不能用路径通配符区分两个项目里的同名依赖。
2. `godu -l 100 .` 遍历未忽略的目录后筛选。默认参数是 10，帮助中写 MB，[实际单位](https://github.com/viktomas/godu/blob/c465a3f13e423987d67dcfc4cf066e8b59f0c106/files/const.go)按 1024² 字节换算。[剪枝条件](https://github.com/viktomas/godu/blob/c465a3f13e423987d67dcfc4cf066e8b59f0c106/files/tree_manipulation.go)保留达到或超过阈值的节点，包括聚合后达到阈值的目录。
3. 用方向键或 hjkl 导航，空格切换标记，退出后标准输出给出所选路径。`-print0` 用 NUL 分隔，能保留含空格、换行的文件名。处置方式由接收清单的程序决定。

## 两次处理同一棵树

[Go 遍历器](https://github.com/viktomas/godu/blob/c465a3f13e423987d67dcfc4cf066e8b59f0c106/files/file_walker.go#L76)并发读取子目录，用通道限制同时工作的数量，互斥保护子列表。读取失败时节点带有 `ReadError`。文件使用 `entry.Size()`，目录在遍历后递归汇总。这个口径不能直接和 macOS 已分配块比较。

[处理器](https://github.com/viktomas/godu/blob/c465a3f13e423987d67dcfc4cf066e8b59f0c106/commands/processor.go)先删去小节点再降序排序，保留原先算出的父级总量。[入口](https://github.com/viktomas/godu/blob/c465a3f13e423987d67dcfc4cf066e8b59f0c106/godu.go#L50)随后启动输入解析、状态处理和终端展示，结束时从最后状态提取标记。若只有 20 个各 6 MiB 的文件，默认筛选可留下 120 MiB 的目录却看不到里面的文件。读数和可见行之和因此可能不同。

**对 DiskHog 的建议**　把「其余小项」与「读取失败」分开。候选清单应保留选择时的日期、路径和当时大小。切换日期后同名条目不应自动继承旧选择。

## 与 DiskHog 的异同

两者都支持从目录追到具体位置。godu 按当前大小收集候选，DiskHog 还能找到当前体积不大、但在所选窗口内持续增长的路径。

[项目仓库](https://github.com/viktomas/godu) · [GitHub stars 数据入口](https://api.github.com/repos/viktomas/godu) · [返回横向对照](README.md)
