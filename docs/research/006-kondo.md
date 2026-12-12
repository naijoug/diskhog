# 006 · Kondo

样本排名第 6，2,620 stars（2026-12-11，洛杉矶）。主要用途为开发项目清理。

## 从发现问题到采取行动

1. 可从一个或多个代码目录开始搜索，识别 Node、Cargo、Swift 等项目及其依赖目录或构建产物。
2. 备份旧项目时，可按最后修改时间筛出长期未动的项目，再核对哪些产物会随构建重新生成。
3. 提供命令行和图形界面，清理命令会提示确认。筛选依据是项目活动时间，而一次构建占用了多少新增空间需要历史测量。

## 与 DiskHog 的异同

两者都能帮助开发者追查磁盘占用。Kondo 从项目出发找到可移除的产物，DiskHog 从周期增量出发定位增长来源。把项目名与产物路径配对，有助于解释同一工具链下的增长。

[项目仓库](https://github.com/tbillington/kondo) · [官方功能说明（固定提交）](https://github.com/tbillington/kondo/blob/1d351ca80b3d3adfad9bbe7db872c27359190210/README.md) · [GitHub stars 数据入口](https://api.github.com/repos/tbillington/kondo) · [返回横向对照](README.md)
