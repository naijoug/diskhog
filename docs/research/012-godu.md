# 012 · godu

样本排名第 12，601 stars（2026-12-11，洛杉矶）。主要用途为终端大文件筛选。

## 从发现问题到采取行动

1. 指定目录开始扫描，可设置显示大小下限。阈值控制哪些结果进入列表，遍历本身仍需执行。
2. 可以用忽略文件按目录名排除整类路径，例如跳过多个项目中的依赖目录。
3. 在终端中标记候选，退出时输出路径清单。用户可以先复核，再交给其他命令处理。

## 与 DiskHog 的异同

两者都支持从目录追到具体位置。godu 按当前大小收集候选，DiskHog 还能找到当前体积不大、但在所选窗口内持续增长的路径。

[项目仓库](https://github.com/viktomas/godu) · [官方功能说明（固定提交）](https://github.com/viktomas/godu/blob/c465a3f13e423987d67dcfc4cf066e8b59f0c106/README.md) · [GitHub stars 数据入口](https://api.github.com/repos/viktomas/godu) · [返回横向对照](README.md)
