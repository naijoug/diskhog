# 001 · Mole

样本排名第 1，77,889 stars（2026-12-11，洛杉矶）。主要用途为 Mac 维护与清理。

[官方使用说明](https://github.com/tw93/Mole/blob/f91c45b48c39bc6fbe66890117a6baa683be0a1c/README.md) · [源码树](https://github.com/tw93/Mole/tree/f91c45b48c39bc6fbe66890117a6baa683be0a1c) · [资料索引](sources.md)

## 从发现问题到采取行动

1. Mac 用户可以先用 `mo analyze` 浏览目录，按条件筛选大文件，再在 Finder 预览所选项目。外接磁盘可指定挂载路径扫描。
2. `mo analyze --json` 为每个条目记录完整、部分或不可读状态，便于解释一个过小的结果。`mo history` 记录执行过的清理操作。
3. 分析器可将选中项移到废纸篓。缓存清理、应用卸载和开发产物清理由各自命令执行。

## 先区分 Mac App 和开源命令行

[官方中文功能文档](https://mole.fit/zh/docs)把原生 Mac App 与 `mo` 分开介绍。Mac App 按应用缓存、开发工具、系统数据等组织待处理项，有单独的 AI 数据入口和手动管理区，可配置缓存删除去向。遇到权限、恢复或应用版本问题先查[官方帮助](https://mole.fit/zh/help)。下述代码证据只覆盖开源 CLI，不能推定两端共享实现。

| 用户目的 | CLI 如何完成 | 需要知道的代价 |
| --- | --- | --- |
| 定位异常 | `mo analyze` 选择位置、筛选、多选、Finder 预览。外接卷需单独指定 | 确认后移入废纸篓。概览有既定排除范围，不能当整盘清单 |
| 清理缓存与卸载残留 | `mo clean` 检查已知缓存、日志、临时项及残留，支持预演和保护清单。卸载已安装应用走 `mo uninstall` | clean 默认永久清理，包含用户废纸篓。卸载默认走废纸篓，操作语义不同 |
| 按项目筛构建产物 | `mo purge` 按项目分组，可跳过整个项目，最近 7 天活跃或活动时间不明的产物默认不勾选 | [执行入口](https://github.com/tw93/Mole/blob/f91c45b48c39bc6fbe66890117a6baa683be0a1c/bin/purge.sh)与[项目规则](https://github.com/tw93/Mole/blob/f91c45b48c39bc6fbe66890117a6baa683be0a1c/lib/clean/purge_shared.sh)独立于分析器。选中的产物会永久删除 |
| 维护与复盘 | status 查看健康指标，optimize 做维护，installer 查安装包，slim 处理通用应用中的 Intel 代码。history 可输出 JSON | [操作日志](https://github.com/tw93/Mole/blob/f91c45b48c39bc6fbe66890117a6baa683be0a1c/lib/core/history.sh)记录执行行为，不能还原当日所有目录的占用 |

## 一次分析如何变成可解释的数字

[外壳入口](https://github.com/tw93/Mole/blob/f91c45b48c39bc6fbe66890117a6baa683be0a1c/bin/analyze.sh)启动 Go 分析器。[扫描调度](https://github.com/tw93/Mole/blob/f91c45b48c39bc6fbe66890117a6baa683be0a1c/cmd/analyze/scanner.go#L294)限制并发，用堆保留靠前条目，终端列表最多 30 项。[目录 JSON](https://github.com/tw93/Mole/blob/f91c45b48c39bc6fbe66890117a6baa683be0a1c/cmd/analyze/json.go#L129)可返回该层全部已扫条目。逐文件计量能处理硬链接和完全共享的 APFS 克隆，快速目录估算仍可能重复计算共享块。

[缓存](https://github.com/tw93/Mole/blob/f91c45b48c39bc6fbe66890117a6baa683be0a1c/cmd/analyze/cache.go#L30)保留部分测量的状态，临时超时不应覆盖完整值。终端数字尾部的 + 表示已知下限，unknown 表示无法测量。脚本要同时看结果和子项的 `scan_status`。即使进程成功退出，`partial` 也不能当作完整值，`unavailable` 配合 0 不能推断目录为空。

[废纸篓路由](https://github.com/tw93/Mole/blob/f91c45b48c39bc6fbe66890117a6baa683be0a1c/cmd/analyze/delete.go#L138)和[路径检查](https://github.com/tw93/Mole/blob/f91c45b48c39bc6fbe66890117a6baa683be0a1c/cmd/analyze/delete.go#L309)把选择与实际执行分开。设计依据见[保护设计](https://github.com/tw93/Mole/blob/f91c45b48c39bc6fbe66890117a6baa683be0a1c/docs/SECURITY_DESIGN.md)、[中文使用说明](https://github.com/tw93/Mole/blob/f91c45b48c39bc6fbe66890117a6baa683be0a1c/README_CN.md)和[插件说明](https://github.com/tw93/Mole/blob/f91c45b48c39bc6fbe66890117a6baa683be0a1c/plugins/mole/README.zh.md)。

**对 DiskHog 的建议**　保留扫描根诊断，在部分结果旁显示「至少已测多少」。让一个不可读目录落在可见排行之外，验收时总览仍应显示缺口，历史基线保持原值。

## 与 DiskHog 的异同

两者都能从占用条目追到 Finder。Mole 适合处理“这些文件现在能清掉多少”。要回答“一周里哪个应用增长最多”，DiskHog 会比较两次测量并合并同一应用分散在多处的目录。

[项目仓库](https://github.com/tw93/Mole) · [GitHub stars 数据入口](https://api.github.com/repos/tw93/Mole) · [返回横向对照](README.md)
