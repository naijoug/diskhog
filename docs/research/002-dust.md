# 002 · dust

样本排名第 2，12,886 stars（2026-12-11，洛杉矶）。主要用途为终端占用速览。

## 从发现问题到采取行动

1. 在一个或多个目录运行 `dust` 即可看到较大的分支。输出按终端高度裁剪，树形条把子目录与父目录的占比放在同一屏。
2. 默认显示磁盘占用，可用 `-s` 切换到逻辑长度。`-d` 控制深度，`-F` 只看文件，`-t` 按类型汇总，`-j` 输出 JSON。
3. 适合在终端快速决定下一步查看哪个分支。保留一次执行的输出也方便在故障记录里说明当时的分布。

## 与 DiskHog 的异同

两者都保留目录层级。一个长期占用很大的目录会出现在 dust 的显眼位置，DiskHog 的增长排序则会突出原本很小、近期突然变大的目录。

[项目仓库](https://github.com/bootandy/dust) · [官方功能说明（固定提交）](https://github.com/bootandy/dust/blob/09f8f43d21d5706baa62375c966fbe33c29a38f1/README.md) · [GitHub stars 数据入口](https://api.github.com/repos/bootandy/dust) · [返回横向对照](README.md)
