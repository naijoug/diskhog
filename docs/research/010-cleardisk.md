# 010 · ClearDisk

样本排名第 10，773 stars（2026-12-11，洛杉矶）。主要用途为Mac 菜单栏缓存监测。

## 从发现问题到采取行动

1. 从菜单栏查看磁盘压力。项目说明每 5 分钟刷新可用容量，每 30 分钟扫描已知开发缓存，另有项目产物扫描入口。
2. 用 90 天的容量历史做线性回归，预测磁盘何时可能用满。Xcode DerivedData 可按项目拆分，缓存条目同时说明删除代价。
3. 用户可按风险挑选缓存移入废纸篓。界面分别记账已移入废纸篓的字节数和清空后实际回收的空间。

## 与 DiskHog 的异同

两者都有菜单栏和历史数据。ClearDisk 把整盘趋势与已知缓存清单结合，便于回答“何时会满、现在能清哪些缓存”。DiskHog 可在两个观测日之间追查任意已记录目录或应用的净增长。

[项目仓库](https://github.com/bysiber/cleardisk) · [官方功能说明（固定提交）](https://github.com/bysiber/cleardisk/blob/fb5429c4f8a2ee37340840150153a08e074fdff8/README.md) · [GitHub stars 数据入口](https://api.github.com/repos/bysiber/cleardisk) · [返回横向对照](README.md)
