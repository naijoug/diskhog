# 003 · dua-cli

样本排名第 3，6,657 stars（2026-12-11，洛杉矶）。主要用途为终端分析与开发产物清理。

[官方使用说明](https://github.com/Byron/dua-cli/blob/9168551ae9dd552482441b9857893b358e1dac1e/README.md) · [源码树](https://github.com/Byron/dua-cli/tree/9168551ae9dd552482441b9857893b358e1dac1e) · [资料索引](sources.md)

## 从发现问题到采取行动

1. `dua aggregate` 汇总指定路径，`--depth` 展开目录层级。需要查看整棵树时，`dua flamegraph` 将路径各层的占用绘成 SVG。已有两份快照时，可直接用 `dua diff` 看变化。
2. macOS 上可选择对完全共享数据的 APFS 克隆去重。部分共享块有单独的计量限制。逻辑长度则可通过另一选项查看。
3. `dua clean` 按大小列出候选，如 Cargo 的 `target` 或 Node 项目的 `node_modules`。在 Git 仓库还检查忽略规则和已跟踪文件，由用户标记后处理。

## 三条不同的工作流

| 任务 | 具体操作 | 结果和限制 |
| --- | --- | --- |
| 快速估量 | `dua aggregate` 按输入汇总，`--depth` 输出缩进树。交互模式可搜索、排序、标记 | macOS 的 `--deduplicate-apfs-clones` 额外读取克隆信息，只合并完全共享的数据。启用逻辑长度时仍逐份计数 |
| 保留现场 | 在交互模式用 `--export` 写出遍历结果。用 `--import` 重放，或交给 `stacks` 和 `flamegraph` | 保存的是当时的元数据，日后画图无需重新访问原目录 |
| 找构建产物 | `dua clean` 在共享父目录下分组。小写 r 复查当前候选，大写 R 重新发现，刷新会清空标记 | 标记组只选中候选。发现深度可以限制，命中后仍完整计量。此模式不接受快照导入导出 |

## README 之外的关键能力 · 离线差分

[命令定义](https://github.com/Byron/dua-cli/blob/9168551ae9dd552482441b9857893b358e1dac1e/src/options.rs#L294)和[实际分发](https://github.com/Byron/dua-cli/blob/9168551ae9dd552482441b9857893b358e1dac1e/src/main.rs#L313)都接入了 `dua diff old.dua new.dua`。可通过 `--directories-only` 看目录合计，`--prefix` 聚焦子树，`--depth` 折叠深层，`--summary-limit` 分别限制最大新增、移除列表，默认各 5 条。这里使用已有文件，不能临时加遍历参数改变计量方式。

- **扫描与存储**　[后台遍历](https://github.com/Byron/dua-cli/blob/9168551ae9dd552482441b9857893b358e1dac1e/src/traverse.rs#L1077)产生事件供交互树消费。[快照编解码](https://github.com/Byron/dua-cli/blob/9168551ae9dd552482441b9857893b358e1dac1e/src/snapshot/mod.rs#L13)用文件标记、版本、平台路径编码和记录标志表示目录、元数据错误等。可继续读[底层库说明](https://github.com/Byron/dua-cli/blob/9168551ae9dd552482441b9857893b358e1dac1e/crates/dua-lib/README.md)和 [macOS 元数据实现](https://github.com/Byron/dua-cli/blob/9168551ae9dd552482441b9857893b358e1dac1e/crates/dua-lib/src/macos/mod.rs#L610)。
- **比较**　两个文件并发准备，随后[流式差分](https://github.com/Byron/dua-cli/blob/9168551ae9dd552482441b9857893b358e1dac1e/src/diff.rs#L245)边读边写变化，另一线程维护摘要，无需同时构造两棵完整树。折叠层以下仍统计新增和移除。根按保存位置及路径匹配，交换两个根可能产生虚假的增删。
- **候选判定**　[发现规则](https://github.com/Byron/dua-cli/blob/9168551ae9dd552482441b9857893b358e1dac1e/src/clean.rs#L38)结合父级清单识别 Cargo、Node 等目录。[Git 检查](https://github.com/Byron/dua-cli/blob/9168551ae9dd552482441b9857893b358e1dac1e/src/clean/git.rs#L14)要求候选被忽略且内部无受跟踪路径。仅凭名称无法断言可删除。

**对 DiskHog 的建议**　把「净增 0」展开成可核对的两侧变化。例如一次构建移走 4 GB、又写入 4 GB，目录合计不变。仅当快照保留两侧子项时显示已知增减，并标明聚合遗漏。多根顺序改变要先按身份对齐。

## 与 DiskHog 的异同

两者都能对比两个时点。dua 由用户指定两份遍历文件，同时能识别构建产物。DiskHog 自动积累每日基线，按应用合并分散的目录。

[项目仓库](https://github.com/Byron/dua-cli) · [GitHub stars 数据入口](https://api.github.com/repos/Byron/dua-cli) · [返回横向对照](README.md)
