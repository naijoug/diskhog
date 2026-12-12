# 003 · dua-cli

样本排名第 3，6,657 stars（2026-12-11，洛杉矶）。主要用途为终端分析与开发产物清理。

## 从发现问题到采取行动

1. `dua aggregate` 汇总指定路径，`--depth` 展开目录层级。需要查看整棵树时，`dua flamegraph` 将路径各层的占用绘成 SVG。
2. macOS 上可选择对完全共享数据的 APFS 克隆去重。部分共享块有单独的计量限制。逻辑长度则可通过另一选项查看。
3. `dua clean` 按大小列出候选，如 Cargo 的 `target` 或 Node 项目的 `node_modules`。在 Git 仓库还检查忽略规则和已跟踪文件，由用户标记后处理。

## 与 DiskHog 的异同

两者都能把开发目录从一长串路径中找出来。dua 用项目结构筛出可处置的构建产物。DiskHog 用快照解释这些路径近期贡献了多少增量。

[项目仓库](https://github.com/Byron/dua-cli) · [官方功能说明（固定提交）](https://github.com/Byron/dua-cli/blob/9168551ae9dd552482441b9857893b358e1dac1e/README.md) · [GitHub stars 数据入口](https://api.github.com/repos/Byron/dua-cli) · [返回横向对照](README.md)
