# 006 · Kondo

样本排名第 6，2,620 stars（2026-12-11，洛杉矶）。主要用途为开发项目清理。

[官方使用说明](https://github.com/tbillington/kondo/blob/1d351ca80b3d3adfad9bbe7db872c27359190210/README.md) · [源码树](https://github.com/tbillington/kondo/tree/1d351ca80b3d3adfad9bbe7db872c27359190210) · [资料索引](sources.md)

## 从发现问题到采取行动

1. 可从一个或多个代码目录开始搜索，识别 Node、Cargo、Swift 等项目及其依赖目录或构建产物。
2. 备份旧项目时，可按最后修改时间筛出长期未动的项目，再核对哪些产物会随构建重新生成。
3. 提供命令行和图形界面，默认交互模式会提示确认。筛选依据是项目活动时间，而要知道一次构建净增加多少字节，还需要前后两次测量。

## 项目识别与清理边界

用 `kondo --dry-run --older 3M .` 预览至少三个月未修改的候选。大写 M 表示月，小写 m 表示分钟。可传多个工作区，也可排除目录、限制在同一文件系统或选择跟随符号链接。常规交互允许逐项同意、跳过、全选或退出。[参数定义](https://github.com/tbillington/kondo/blob/1d351ca80b3d3adfad9bbe7db872c27359190210/kondo/src/main.rs#L26)另有免确认模式，预览与该模式互斥。

| 项目线索 | 识别后关注的相对目录 | 产品上的注意点 |
| --- | --- | --- |
| `Package.swift` | `.build`、`.swiftpm` | Swift 包的本地产物与 Xcode 集中存放的 DerivedData 需要不同的归属依据 |
| `Cargo.toml` | `target`、`.xwin-cache` | 同名 target 也可能来自 Maven，展示命中的项目类型有助判断 |
| 含 `package.json` 的普通 Node 项目 | `node_modules`、`.angular` | React Native 另有识别规则。工作区内层依赖未必单独列出 |

## 发现、计算与执行

[共享 Rust 库](https://github.com/tbillington/kondo/blob/1d351ca80b3d3adfad9bbe7db872c27359190210/kondo-lib/src/lib.rs#L373)以目录迭代器查找标志文件，命中项目后调用 `skip_current_dir`。这减少了继续进入依赖目录的代价，也可能漏掉嵌套项目。[项目时间](https://github.com/tbillington/kondo/blob/1d351ca80b3d3adfad9bbe7db872c27359190210/kondo-lib/src/lib.rs#L209)从项目根和遍历到的条目取最新修改时间，受忽略规则和遍历选项影响，无法推断最后一次运行时间。

[大小统计](https://github.com/tbillington/kondo/blob/1d351ca80b3d3adfad9bbe7db872c27359190210/kondo-lib/src/lib.rs#L505)累加普通文件长度，跳过获取失败的条目。[CLI 管线](https://github.com/tbillington/kondo/blob/1d351ca80b3d3adfad9bbe7db872c27359190210/kondo/src/main.rs#L353)以通道连接扫描、确认和删除线程，另有[图形前端](https://github.com/tbillington/kondo/blob/1d351ca80b3d3adfad9bbe7db872c27359190210/kondo-ui/src/main.rs)。[清理函数](https://github.com/tbillington/kondo/blob/1d351ca80b3d3adfad9bbe7db872c27359190210/kondo-lib/src/lib.rs#L317)递归移除已存在的产物目录，错误另行打印。预估字节不等于成功回收值。

**对 DiskHog 的建议**　可将项目清单、产物相对路径和识别理由一起放进只读详情。用外层 Node 工作区嵌套 Rust 项目做验收，未发现的内层项目不能显示为零，也要避免两级重复计入。与 [dua-cli](003-dua-cli.md) 对照时，另查 Git 跟踪状态。历史支持范围见[更新日志](https://github.com/tbillington/kondo/blob/1d351ca80b3d3adfad9bbe7db872c27359190210/CHANGELOG.md)。

## 与 DiskHog 的异同

两者都能帮助开发者追查磁盘占用。Kondo 从项目出发找到可移除的产物，DiskHog 从周期增量出发定位增长来源。把项目名与产物路径配对，有助于解释同一工具链下的增长。

[项目仓库](https://github.com/tbillington/kondo) · [GitHub stars 数据入口](https://api.github.com/repos/tbillington/kondo) · [返回横向对照](README.md)
