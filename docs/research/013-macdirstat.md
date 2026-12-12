# 013 · MacDirStat

样本排名第 13，183 stars（2026-12-11，洛杉矶）。主要用途为原生 Mac 扫描与快照比较。

## 从发现问题到采取行动

1. 扫描任意文件夹，用旭日图和可排序的树形列表定位占用。依赖和缓存目录可折叠成一行，保留总大小及文件数。
2. 保存完成的扫描为 `.mdscan`，随后将当前扫描与保存的结果对比，区分新增、移除、增长和缩小。整棵新增或移除的目录可合并显示。
3. 可导出扫描 CSV；在当前扫描中还可按内容哈希寻找重复项，预估每组重复内容占用的空间。

## 与 DiskHog 的异同

两者均可直接回答“两次扫描之间哪里变大了”。MacDirStat 适合围绕一次安装或构建手动留存前后现场；DiskHog 的每日记录则允许事后选取基准日，并将多处路径合并到同一应用。

[项目仓库](https://github.com/Ti-03/MacDirStat) · [官方功能说明（固定提交）](https://github.com/Ti-03/MacDirStat/blob/077ae52dc2f6279cf383439174d307da4337ccfd/README.md) · [GitHub stars 数据入口](https://api.github.com/repos/Ti-03/MacDirStat) · [返回横向对照](README.md)
