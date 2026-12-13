# 005 · diskonaut

样本排名第 5，3,171 stars（2026-12-11，洛杉矶）。主要用途为终端矩形树图。

[官方使用说明](https://github.com/imsnif/diskonaut/blob/65cd829069e275dc8a3e4493d0da7f8f08055d82/README.md) · [源码树](https://github.com/imsnif/diskonaut/tree/65cd829069e275dc8a3e4493d0da7f8f08055d82) · [资料索引](sources.md)

## 从发现问题到采取行动

1. 从一个路径开始，扫描器把元数据索引到内存。扫描尚在进行时就能浏览已经发现的内容。
2. 终端矩形树图用面积表达占用。沿大块逐层进入子目录，适合在没有桌面图形界面的环境里定位一个大文件。
3. 用户可以在树图内删除文件或目录，并看到本次会话已删除条目的累计大小。

## 扫描时就能操作的树图

从 `diskonaut .` 进入后，[扫描中的键盘操作](https://github.com/imsnif/diskonaut/blob/65cd829069e275dc8a3e4493d0da7f8f08055d82/src/input/controls.rs#L45)包括方向键移动、回车进入目录、Esc 退回上层、加减键缩放和 0 复位。默认面积按占用估算，`--apparent-size` 改看逻辑长度。文件很多时先看大块，再看小项。扫描尚未结束时，后来发现的文件会改变同级比例。

| 环节 | 源码行为 | 对界面的影响 |
| --- | --- | --- |
| 采集 | [入口](https://github.com/imsnif/diskonaut/blob/65cd829069e275dc8a3e4493d0da7f8f08055d82/src/main.rs#L185)用 jwalk 枚举，包含隐藏项，不跟随符号链接。读取失败转换为计数指令 | 有结果可浏览时仍可能存在未读项 |
| 汇总 | [内存树](https://github.com/imsnif/diskonaut/blob/65cd829069e275dc8a3e4493d0da7f8f08055d82/src/state/files/file_tree.rs#L72)按相对路径插入。[文件计量](https://github.com/imsnif/diskonaut/blob/65cd829069e275dc8a3e4493d0da7f8f08055d82/src/state/files/file_or_folder.rs#L64)取不到磁盘占用时退回长度 | 同一个总数可能混有估算值 |
| 布局 | [份额计算](https://github.com/imsnif/diskonaut/blob/65cd829069e275dc8a3e4493d0da7f8f08055d82/src/state/tiles/files_in_folder.rs#L20)对全部为零的目录均分面积。[矩形布局](https://github.com/imsnif/diskonaut/blob/65cd829069e275dc8a3e4493d0da7f8f08055d82/src/state/tiles/treemap.rs#L5)考虑终端字符长宽比和最小宽高 | 看不清的项目可能画不出独立矩形。等大方块也可能全是空文件 |
| 操作 | [删除处理](https://github.com/imsnif/diskonaut/blob/65cd829069e275dc8a3e4493d0da7f8f08055d82/src/app.rs#L238)直接删除文件或递归删除目录，失败显示错误。成功后[会话累计](https://github.com/imsnif/diskonaut/blob/65cd829069e275dc8a3e4493d0da7f8f08055d82/src/app.rs#L286)加上所选项原有大小 | 没有用前后卷容量核算真实回收量，操作也不经过 Finder 废纸篓 |

**对 DiskHog 的建议**　若增加扫描预览，用路径维持选中状态，避免布局刷新后用户点到另一项。用全空目录、极小文件和扫描中途取消三组数据验收，零值需有文字说明，取消不能落入历史。版本演进见[变更记录](https://github.com/imsnif/diskonaut/blob/65cd829069e275dc8a3e4493d0da7f8f08055d82/CHANGELOG.md)。

## 与 DiskHog 的异同

两者都支持从总量下钻到路径。diskonaut 按已删条目的扫描值反馈本次操作。DiskHog 的历史比较还会反映用户离开分析界面后其他应用产生的变化。

[项目仓库](https://github.com/imsnif/diskonaut) · [GitHub stars 数据入口](https://api.github.com/repos/imsnif/diskonaut) · [返回横向对照](README.md)
