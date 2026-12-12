# 001 · Mole

样本排名第 1，77,889 stars（2026-12-11，洛杉矶）。主要用途为Mac 维护与清理。

## 从发现问题到采取行动

1. Mac 用户可以先用 `mo analyze` 浏览目录，按条件筛选大文件，再在 Finder 预览所选项目。外接磁盘可指定挂载路径扫描。
2. `mo analyze --json` 为每个条目记录完整、部分或不可读状态，便于解释一个过小的结果。`mo history` 记录执行过的清理操作。
3. 分析器可将选中项移到废纸篓。缓存清理、应用卸载和开发产物清理由各自命令执行。

## 与 DiskHog 的异同

两者都能从占用条目追到 Finder。Mole 适合处理“这些文件现在能清掉多少”。要回答“一周里哪个应用增长最多”，DiskHog 会比较两次测量并合并同一应用分散在多处的目录。

[项目仓库](https://github.com/tw93/Mole) · [官方功能说明（固定提交）](https://github.com/tw93/Mole/blob/f91c45b48c39bc6fbe66890117a6baa683be0a1c/README.md) · [GitHub stars 数据入口](https://api.github.com/repos/tw93/Mole) · [返回横向对照](README.md)
