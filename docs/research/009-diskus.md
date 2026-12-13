# 009 · diskus

样本排名第 9，1,274 stars（2026-12-11，洛杉矶）。主要用途为终端快速测量。

[官方使用说明](https://github.com/sharkdp/diskus/blob/90196e950017d25b2940e8e0fda51a321ca66e1a/README.md) · [源码树](https://github.com/sharkdp/diskus/tree/90196e950017d25b2940e8e0fda51a321ca66e1a) · [资料索引](sources.md)

## 从发现问题到采取行动

1. 用 diskus 指定一个或多个路径，可得到总量及精确字节数，适合已知可疑路径时快速核对。
2. 并行遍历目录，默认计入目录自身占用；可切换逻辑大小或显式指定是否计入目录项。
3. 两次手工测量要使用一致的参数，读数才有比较意义。单次总量本身无法指出哪个子目录发生变化。

## 如何读一次总量

| 需要核对的变量 | 对读数的影响 |
| --- | --- |
| 输入路径 | 不传路径时使用当前目录。可同时传入多个路径，得到一个合计值，没有各根的分项报告 |
| 实占与逻辑长度 | macOS 上默认以已分配块数乘 512，`-b` 改用文件长度。稀疏文件可能相差很大 |
| 目录自身 | `--directories auto` 在实占模式计入目录，在逻辑模式排除。用 `included` 或 `excluded` 固定这个变量 |
| 单位与速度 | `--size-format` 切换十进制或二进制显示，`-j` 调线程数，`-v` 展开错误。改变显示单位不会改变字节数 |

## 并行读取，集中求和

[命令入口](https://github.com/sharkdp/diskus/blob/90196e950017d25b2940e8e0fda51a321ca66e1a/src/main.rs#L50)把路径和参数交给 Rust 的 `DiskUsage`。[遍历](https://github.com/sharkdp/diskus/blob/90196e950017d25b2940e8e0fda51a321ca66e1a/src/walk.rs#L85)用 Rayon 分配子项，读取链接自身元数据。工作线程向通道发送大小或错误，接收端累加字节，无需为用户保存可下钻的目录树。[计量函数](https://github.com/sharkdp/diskus/blob/90196e950017d25b2940e8e0fda51a321ca66e1a/src/filesize.rs#L10)与[文件身份](https://github.com/sharkdp/diskus/blob/90196e950017d25b2940e8e0fda51a321ca66e1a/src/unique_id.rs#L7)分开，Unix 对有多个硬链接的普通文件用设备号和 inode 去重。重复传入祖先和子目录仍可能重复累计普通文件。

[结果类型](https://github.com/sharkdp/diskus/blob/90196e950017d25b2940e8e0fda51a321ca66e1a/src/walk.rs#L39)遇到已记录错误时拒绝直接取值，调用方可以明确选择忽略错误。[命令行](https://github.com/sharkdp/diskus/blob/90196e950017d25b2940e8e0fda51a321ca66e1a/src/main.rs#L12)会提示风险并打印已测总量。遍历中读取目录失败有错误消息，迭代目录项时的 `flatten()` 则会略过失败项。因此无警告也不能作为完整性证明。参数见[手册](https://github.com/sharkdp/diskus/blob/90196e950017d25b2940e8e0fda51a321ca66e1a/doc/diskus.1)。

**对 DiskHog 的建议**　用一个含稀疏文件、两个硬链接和空目录的样本分别核对计量。错误诊断可以展示已测字节，历史入口仍只接受完整结果。核对前先固定范围、目录项策略和链接策略。

## 与 DiskHog 的异同

diskus 把测量口径和一次读数交给终端用户；DiskHog 会保存带口径的快照，从应用或目录层级解释两次读数的差异。

[项目仓库](https://github.com/sharkdp/diskus) · [GitHub stars 数据入口](https://api.github.com/repos/sharkdp/diskus) · [返回横向对照](README.md)
