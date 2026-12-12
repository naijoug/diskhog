# 009 · diskus

样本排名第 9，1,274 stars（2026-12-11，洛杉矶）。主要用途为终端快速测量。

## 从发现问题到采取行动

1. 进入目标目录运行 diskus，可得到总量及精确字节数，适合已知可疑路径时快速核对。
2. 并行遍历目录，默认计入目录自身占用；可切换逻辑大小或显式指定是否计入目录项。
3. 两次手工测量要使用一致的参数，读数才有比较意义。单次总量本身无法指出哪个子目录发生变化。

## 与 DiskHog 的异同

diskus 把测量口径和一次读数交给终端用户；DiskHog 会保存带口径的快照，从应用或目录层级解释两次读数的差异。

[项目仓库](https://github.com/sharkdp/diskus) · [官方功能说明（固定提交）](https://github.com/sharkdp/diskus/blob/90196e950017d25b2940e8e0fda51a321ca66e1a/README.md) · [GitHub stars 数据入口](https://api.github.com/repos/sharkdp/diskus) · [返回横向对照](README.md)
