# 014 · SDTally

样本排名第 14，112 stars（2026-12-11，洛杉矶）。主要用途为 Mac 系统数据归因与增长分析。

[官方使用说明](https://github.com/guiselig/sdtally/blob/128f8cf76ebdb6dc267f86235056026553b7ec2f/README.md) · [源码树](https://github.com/guiselig/sdtally/tree/128f8cf76ebdb6dc267f86235056026553b7ec2f) · [资料索引](sources.md)

## 从发现问题到采取行动

1. 从菜单栏或 SwiftUI 应用查看磁盘和系统数据，按已分配空间浏览目录及其所属应用。无法测量的部分会标明原因。
2. 历史视图呈现上次测量后发生的变化，以拟合的 GB/日描述目录增长，并区分持续增长、突增、稳定和缩小。
3. 整盘一天增长 10 GB、可用空间低于设定值或交换空间超过阈值时可告警；可导出 JSON 或 PDF，并可在分享时替换个人名称。

## 从「系统数据」到能解释的路径

SDTally 把系统设置中的「系统数据」视作分类后剩下的部分。用户先看系统读数及来源，再看 APFS 容器、卷、可清除空间、本地快照和交换文件，最后才从大目录排行下钻到应用。建议卡解释移除代价和系统是否会自行清理，提供人工操作指引。产品本身不代为清理用户文件。

| 任务 | 采集方式 | 保存与复核 |
| --- | --- | --- |
| 看现在的余量 | SwiftUI 启动内嵌 Rust CLI 做快速读取，前后台有不同[刷新间隔](https://github.com/guiselig/sdtally/blob/128f8cf76ebdb6dc267f86235056026553b7ec2f/app/Sources/SDTally/Ritmos.swift) | `pontos.jsonl` 每小时一个容量点，保留 400 天 |
| 找近期变大的目录 | 自动模式先完整遍历一次，用 [FSEvents](https://github.com/guiselig/sdtally/blob/128f8cf76ebdb6dc267f86235056026553b7ec2f/src/sys/fsevents.rs) 标识需重读目录。[常驻目录树](https://github.com/guiselig/sdtally/blob/128f8cf76ebdb6dc267f86235056026553b7ec2f/src/walk/vivo.rs)扣减旧贡献并加入新贡献 | `auto.json` 缓存最近结果，`pastas.jsonl` 每小时取大目录排行中未折叠的路径，保留 90 天。离开排行的小时按缺测处理 |
| 核对某个时间点 | 手动完整测量使用管理员权限，额外读取文件级信息和扩展属性，最多列 30 个至少 100 MB 的大文件 | [存储层](https://github.com/guiselig/sdtally/blob/128f8cf76ebdb6dc267f86235056026553b7ec2f/app/Sources/SDTally/Historico.swift#L105)保存原始 JSON，按 100 份或 50 MB 清理，至少留最新一份。CLI 可查询最近、历史及最近两次之差 |

[执行器](https://github.com/guiselig/sdtally/blob/128f8cf76ebdb6dc267f86235056026553b7ec2f/app/Sources/SDTally/Executor.swift)负责连接界面和测量进程。[README 的架构说明](https://github.com/guiselig/sdtally/blob/128f8cf76ebdb6dc267f86235056026553b7ec2f/README.md#L351)把计算归到 Rust。实际分工更细，Rust 负责采集和卷账目，Swift 还会用历史样本计算下文的目录增长模式。常规自动模式受当前权限限制。可选的 [XPC 辅助程序说明](https://github.com/guiselig/sdtally/wiki/Passwordless-Root-helper)涉及更高权限和不同覆盖面。自动与手动结果粒度不同，不能不加区分地拼接成一条曲线。

## 三种证据决定一行数字怎样解释

- **测到了多少**　[账目模型](https://github.com/guiselig/sdtally/blob/128f8cf76ebdb6dc267f86235056026553b7ec2f/src/ledger.rs)把已测、部分、未测和当前系统不提供分开。[JSON 约定](https://github.com/guiselig/sdtally/blob/128f8cf76ebdb6dc267f86235056026553b7ec2f/docs/json-schema.md)给出值、状态、原因、来源。部分值是下限，未测可为空。卷已用量扣除已解释项后的差额保留为待解释部分。
- **归谁所有**　[归属规则](https://github.com/guiselig/sdtally/blob/128f8cf76ebdb6dc267f86235056026553b7ec2f/src/owners.rs)从应用包、容器标识、签名声明的群组、目录名匹配已安装的 bundle ID 等来源取证。多个应用共用群组时不强行选一个，按应用名匹配也要求唯一。可在界面给没有建议卡的目录起别名。
- **能否分享**　[导出层](https://github.com/guiselig/sdtally/blob/128f8cf76ebdb6dc267f86235056026553b7ec2f/app/Sources/SDTally/Relatorio.swift)支持 PDF 和 JSON，默认建议替换个人名称。[脱敏器](https://github.com/guiselig/sdtally/blob/128f8cf76ebdb6dc267f86235056026553b7ec2f/src/redigir.rs)在输出边界处理名称，保留行数、数值和本地原始历史。另有[只读 MCP 接口](https://github.com/guiselig/sdtally/blob/128f8cf76ebdb6dc267f86235056026553b7ec2f/src/mcp.rs)供查询摘要、最后测量、历史和变化。

## 排名与增长标签分别如何计算

[目录变化排行](https://github.com/guiselig/sdtally/blob/128f8cf76ebdb6dc267f86235056026553b7ec2f/app/Sources/SDTally/HistoricoView.swift#L239)要求窗口内至少出现两次，以该路径首次和末次出现的数值作差，绝对变化至少 10 MB，按绝对值取前十。不同路径的有效起止时间可能不同。

[增长分类](https://github.com/guiselig/sdtally/blob/128f8cf76ebdb6dc267f86235056026553b7ec2f/app/Sources/SDTally/Crescimento.swift#L23)另需至少 6 个有效点、跨度至少 24 小时。用实际时间和字节数作最小二乘拟合，斜率换算为每天增长量。标签另按以下顺序判断。

1. 首尾差的绝对值小于「100 MB 与首尾较大值的 2% 中的较大者」时判稳定。超出稳定范围且净减时判缩小。
2. 对净增序列，取全部相邻步数的 10% 向上取整，至少一步。若最大的这些正增量合计占全部正增量的 60% 或以上，判突增，否则判持续增长。
3. 六个等间隔读数覆盖 25 小时，分别为 1、1、1、5、5、5 GB。一个区间贡献全部正增量，故判突增。若只有头尾两个点，仍可能进变化排行，但不能判模式。

**对 DiskHog 的建议**　保留当前按连续记录日判断的规则。详情可增加「有效样本数、实际窗口、归属依据」，区分观察到的速度和对未来余量的预测。验收时让一个共享目录出现两个可能的应用，再让其中一天缺少明细，检查能否同时解释归属不确定和趋势缺测。

[Wiki 首页](https://github.com/guiselig/sdtally/wiki)概括为不联网，但该说法不适用于整个应用。测量工具可离线工作，应用有单独的[更新模块](https://github.com/guiselig/sdtally/blob/128f8cf76ebdb6dc267f86235056026553b7ec2f/app/Sources/SDTally/Atualizacao/Atualizacoes.swift#L59)，可向 GitHub 查询版本。

继续查阅[官方 Wiki](https://github.com/guiselig/sdtally/wiki)、[存储模型](https://github.com/guiselig/sdtally/blob/128f8cf76ebdb6dc267f86235056026553b7ec2f/docs/01-modelo-de-armazenamento.md)、[计量陷阱](https://github.com/guiselig/sdtally/blob/128f8cf76ebdb6dc267f86235056026553b7ec2f/docs/02-armadilhas-de-medicao.md)、[平台限制](https://github.com/guiselig/sdtally/blob/128f8cf76ebdb6dc267f86235056026553b7ec2f/docs/03-restricoes-de-plataforma.md)、[建议目录](https://github.com/guiselig/sdtally/blob/128f8cf76ebdb6dc267f86235056026553b7ec2f/docs/04-catalogo-de-alvos.md)与[独立研究采集器](https://github.com/guiselig/sdtally/blob/128f8cf76ebdb6dc267f86235056026553b7ec2f/docs/sdc-coleta.md)。

## 与 DiskHog 的异同

这是样本中与 DiskHog 的菜单栏、历史比较和应用归因同时重合的产品。SDTally 从解释 macOS 系统数据与未测部分切入；DiskHog 从每日基线切入，用应用榜和目录变化树追查所选周期。

[项目仓库](https://github.com/guiselig/sdtally) · [GitHub stars 数据入口](https://api.github.com/repos/guiselig/sdtally) · [返回横向对照](README.md)
