# 002 · dust

样本排名第 2，12,886 stars（2026-12-11，洛杉矶）。主要用途为终端占用速览。

[官方使用说明](https://github.com/bootandy/dust/blob/09f8f43d21d5706baa62375c966fbe33c29a38f1/README.md) · [源码树](https://github.com/bootandy/dust/tree/09f8f43d21d5706baa62375c966fbe33c29a38f1) · [资料索引](sources.md)

## 从发现问题到采取行动

1. 在一个或多个目录运行 `dust` 即可看到较大的分支。输出按终端高度裁剪，树形条按展示树根的总量计算各分支占比。
2. 默认显示磁盘占用，可用 `-s` 切换到逻辑长度。`-d` 控制深度，`-F` 只看文件，`-t` 按类型汇总，`-j` 输出 JSON。
3. 适合在终端快速决定下一步查看哪个分支。保留一次执行的输出也方便在故障记录里说明当时的分布。

## 一屏里该留哪些信息

| 排查问题 | 用法与输出 | 解读限制 |
| --- | --- | --- |
| 先看哪一层 | `dust -n 20 -d 3 .` 限制行数和层级，`--collapse` 可收起指定名称的分支 | 折叠保留该节点的总量，不能用可见行相加还原总量 |
| 是几个大文件还是海量小文件 | `-F` 看文件，`-D` 看目录，`-f` 改为计数，`-t` 按扩展名聚合 | 同一条形在不同模式下可能代表字节或数量 |
| 只查某一组数据 | `-X` 忽略名称，`-x` 限制文件系统，`-e`、`-v` 按正则包含或排除，`-z` 限制最小显示量 | 排除路径会改变统计范围，隐藏小行只影响展示 |
| 交给脚本或读屏器 | `--files0-from` 接受 NUL 分隔路径，`-j` 输出 JSON，`-R` 用深度列代替树形符号 | JSON 序列化展示树，显式裁剪条件仍有影响 |

## 从目录到占比条

1. Rust [入口与输出选择](https://github.com/bootandy/dust/blob/09f8f43d21d5706baa62375c966fbe33c29a38f1/src/main.rs#L156)把终端高度换成默认行数。指定深度或 JSON 时不再依赖屏幕高度。[遍历器](https://github.com/bootandy/dust/blob/09f8f43d21d5706baa62375c966fbe33c29a38f1/src/dir_walker.rs#L86)并行读取目录，在普通占用模式下用设备号和 inode 处理硬链接，再向上合计。
2. [大项筛选](https://github.com/bootandy/dust/blob/09f8f43d21d5706baa62375c966fbe33c29a38f1/src/filter.rs#L23)用最大堆逐步选择分支，保留允许展示的路径，再重建层级或平铺结果。[按类型汇总](https://github.com/bootandy/dust/blob/09f8f43d21d5706baa62375c966fbe33c29a38f1/src/filter_type.rs)提供另一种分组。压缩的是展示结果，扫描开销仍可能很大。
3. [比例计算](https://github.com/bootandy/dust/blob/09f8f43d21d5706baa62375c966fbe33c29a38f1/src/display.rs#L75)将节点值除以 [展示树根的大小](https://github.com/bootandy/dust/blob/09f8f43d21d5706baa62375c966fbe33c29a38f1/src/display.rs#L167)。根 100 GB、父目录 20 GB、子目录 5 GB 时，子项显示 5%。DiskHog 的「占父目录」在同一例子应为 25%。

**对 DiskHog 的建议**　保留现有父级比例，在详情增加全局占比时写清分母和扫描范围。验收时隐藏同级小项，两个比例都应保持不变。可从[命令手册](https://github.com/bootandy/dust/blob/09f8f43d21d5706baa62375c966fbe33c29a38f1/man-page/dust.1)和[配置加载](https://github.com/bootandy/dust/blob/09f8f43d21d5706baa62375c966fbe33c29a38f1/src/config.rs)核对可持久化的筛选条件。

## 与 DiskHog 的异同

两者都保留目录层级。一个长期占用很大的目录会出现在 dust 的显眼位置，DiskHog 的增长排序则会突出原本很小、近期突然变大的目录。

[项目仓库](https://github.com/bootandy/dust) · [GitHub stars 数据入口](https://api.github.com/repos/bootandy/dust) · [返回横向对照](README.md)
