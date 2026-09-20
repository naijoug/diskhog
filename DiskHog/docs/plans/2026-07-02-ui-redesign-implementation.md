# DiskHog 全新 UI 实施计划

> 状态：待实施提案（2026-09-20 核对）。当前源码尚未引入本计划的设计常量层和容量总览组件。文案逐字保留、阶段顺序和提交建议仅适用于实施这次 UI 重设计。现行架构见[架构指南](../guides/architecture.md)。

> 将 `designs/diskhog-redesign.design/` 中的全新 UI 设计（苹果 macOS 深色风）落地到现有 SwiftUI 项目的工程实施方案。
>
> 设计稿位置：`designs/diskhog-redesign.design/`（4 个页面 + 配色定义 `colors_and_type.css`）
> 适用代码根：`DiskHog/DiskHog/`
> 文档日期：2026-06-29

---

## 1. 目标与范围

### 1.1 设计目标

把当前依赖系统默认外观、颜色散落硬编码的界面，升级为一套**统一、克制、苹果原生深色质感**的视觉系统：

- 引入集中管理的设计 token（颜色 / 字体 / 圆角 / 间距），替代散落在各视图的 `.blue` / `.orange` / `Color.gray.opacity(0.05)` 等硬编码。
- 强调色统一为 macOS 系统蓝 `#0A84FF`，背景采用苹果暖灰炭黑分层（`#161617 / #1e1e1e / #2c2c2e`）。
- 磁盘占用列表新增**行内横向占用条形**可视化，强化"谁在吃硬盘"的一眼可读性。
- 磁盘占用页顶部新增**容量总览环形图**（已用 / 可用 / 总量）。
- 统计分布饼图配色由原**彩虹七色**改为**蓝色明度梯度 + 中性灰**，与品牌统一。

### 1.2 范围约束（必须遵守 AGENTS.md）

| 约束 | 说明 |
|------|------|
| 保留中文文案 | 所有现有产品 UI 中文文案逐字保留，不做改写或英文化（标语 "Find what's hogging your disk" 保持英文） |
| 信息架构不变 | 维持「权限引导 → 磁盘占用 / 统计」双 Tab 的菜单栏弹窗形态 |
| 数据维度不变 | 沿用 `DiskItem` / `DiskSnapshot` / `ChartDataPoint` 现有字段，不改数据模型 |
| 行为不变优先 | 仅做视觉层重构；涉及 `Services` / `ViewModels` 行为变更时需补充或更新测试 |
| 不手改 pbxproj | 除非新增源文件需要登记，避免手工编辑 `project.pbxproj` |

### 1.3 不在本次范围

- 不改扫描逻辑、快照调度、持久化等业务服务行为。
- 不改窗口固定尺寸策略（主界面 600×800、欢迎页 500×600）保持；自适应可作为后续迭代。
- 不新增功能页面（搜索、设置等）。

---

## 2. 设计 Token 映射（CSS → SwiftUI）

设计稿用 CSS 变量集中定义视觉 token。落地时需在 SwiftUI 侧建立等价的**设计常量层**，作为后续所有视图取色取值的唯一来源（消除硬编码坏味道：神秘命名 / 重复代码）。

### 2.1 颜色映射表（深色模式取值）

| 设计 Token（CSS） | 深色取值 | SwiftUI 语义常量 | 当前散落用法 |
|------|------|------|------|
| `--dh-bg` | `#161617` | `DHColor.background` | 窗口最外层底色 |
| `--dh-surface` | `#1e1e1e` | `DHColor.surface` | 卡片 / 面板（替代 `controlBackgroundColor`） |
| `--dh-surface-2` | `#2c2c2e` | `DHColor.surfaceSecondary` | 次级面（替代 `Color.gray.opacity(0.05)`） |
| `--dh-border` | `rgba(255,255,255,0.10)` | `DHColor.border` | 分隔线 / 描边 |
| `--dh-border-strong` | `rgba(255,255,255,0.18)` | `DHColor.borderStrong` | 强描边 |
| `--dh-text` | `#f5f5f7` | `DHColor.text` | 主文字 |
| `--dh-text-muted` | `#aeaeb2` | `DHColor.textMuted` | 次要文字（替代 `.secondary`） |
| `--dh-text-faint` | `#636366` | `DHColor.textFaint` | 路径 / 弱化文字 |
| `--dh-primary` | `#0A84FF` | `DHColor.primary` | 强调色（替代 `.blue`） |
| `--dh-primary-soft` | `rgba(10,132,255,0.18)` | `DHColor.primarySoft` | 激活态浅底 |
| `--dh-state-success` | `#30D158` | `DHColor.success` | 正常 / 充足 |
| `--dh-state-warning` | `#FF9F0A` | `DHColor.warning` | 权限提示 / 容量增长（替代 `.orange`） |
| `--dh-state-error` | `#FF453A` | `DHColor.error` | 错误态 |
| `--dh-state-info` | `#64D2FF` | `DHColor.info` | 信息提示 |

### 2.2 圆角 / 字体映射

| Token | 取值 | SwiftUI 常量 |
|------|------|------|
| `--dh-radius-sm` | 6px | `DHRadius.sm` |
| `--dh-radius-md` | 10px | `DHRadius.md` |
| `--dh-radius-lg` | 16px | `DHRadius.lg` |
| 字体 | San Francisco 系统字栈 | 沿用 SwiftUI 默认 `.font(.system)`，无需自定义字体文件 |

> 说明：苹果原生深色背景在 SwiftUI 中可直接复用 `Color(nsColor:)` 系统语义色以自动适配明暗。但为了与设计稿精确一致，建议显式定义 `DHColor`，并在 Asset Catalog 中为每个色值配置 Any/Dark 两套外观（见 4.1）。

---

## 3. 现状差异分析（逐文件）

| 文件 | 现状 | 目标改动 | 改动强度 |
|------|------|------|------|
| `Views/ContentView.swift` | 头部图标 `.blue` 硬编码；Tab 用两个 `.bordered` 按钮 | 头部 / Tab 改用 `DHColor`；Tab 升级为分段控件样式（主色浅底激活态） | 中 |
| `Views/WelcomeView.swift` | 权限引导，`.blue` 图标 + `.orange` 锁 | 套用 token；四步骤徽标改主色浅底；按钮改主色实心 + 幽灵描边 | 中 |
| `Views/DiskUsageListView.swift` | 列表 + 四态（加载/错误/空/正常） | 新增顶部容量总览环形图；四态视觉套 token | 中高 |
| `Views/DiskItemRow.swift` | 图标 + 名称 + 大小 + 百分比文字 | **新增行内横向占用条形**；颜色套 token | 中高 |
| `Views/StatisticsView.swift` | 折线/饼图，颜色硬编码，分类彩虹七色 | 折线 / 面积改主色；饼图分类改蓝色明度梯度 + 灰；卡片底色套 token | 中高 |
| 新增 `DesignSystem/DHColor.swift` 等 | 无 | 新建设计常量层 | 新增 |

---

## 4. 实施步骤（分阶段）

> 采用小步重构原则：每完成一个阶段即可编译、可运行、可回归测试，避免大爆炸式改动。

### 阶段 0 — 建立设计系统常量层（基础，必须先做）

新建目录 `DiskHog/DiskHog/DesignSystem/`，加入以下文件：

1. `DHColor.swift` — 颜色语义常量（见 2.1），每个值从 Asset Catalog 颜色集读取或直接以 `Color(red:green:blue:)` 定义深/浅两套。
2. `DHRadius.swift` — 圆角常量（见 2.2）。
3. `DHText.swift` — 字体修饰符（`dhH1 / dhH2 / dhH3 / dhBody / dhCaption`）对应设计稿排版 helper。

**Asset Catalog 配置（4.1）**：在 `Assets.xcassets` 中为关键色（primary / background / surface / surfaceSecondary / 文字三级 / 四个状态色）各建一个 Color Set，设置 Appearances = Any, Dark，分别填入浅色与深色取值。这样可自动跟随系统明暗，且不在代码里散落 HEX。

验收：项目可编译；`DHColor.primary` 等常量可在 Preview 中正确取色。

### 阶段 1 — ContentView 外壳与 Tab

1. 头部品牌区图标改 `DHColor.primary`，背景改 `DHColor.surface`。
2. Tab 区由两个 `.bordered` 按钮重构为分段控件式：激活项 `DHColor.primarySoft` 底 + `DHColor.primary` 文字，非激活 `DHColor.textMuted`。
3. 抽取 `TabBarView` 子视图（消除 ContentView 过长函数坏味道），通过绑定 `selectedTab` 驱动激活态。

验收：两个 Tab 切换正常；激活态视觉与 `pages/usage.html` 顶部一致；无障碍标识符 `diskUsageTab` / `statisticsTab` 保留。

### 阶段 2 — WelcomeView 权限引导

1. 全量替换 `.blue` / `.orange` 为 `DHColor.primary` / `DHColor.warning`。
2. 大图标加 `DHColor.primarySoft` 圆角底衬。
3. 四步骤序号徽标改主色浅底圆形 + 主色数字。
4. 按钮：「打开系统设置」改 `DHColor.primary` 实心；「检查权限」改幽灵描边按钮（`DHColor.borderStrong` 描边）。

验收：四步骤文案逐字保留；权限检查交互行为不变；视觉对齐 `pages/welcome.html`。

### 阶段 3 — DiskItemRow 行内占用条形（核心增强）

1. 在名称行下方或右侧新增一条横向进度条：
   - 轨道 `DHColor.surfaceSecondary`，填充 `DHColor.primary`，高 4–6px，圆角 full。
   - 填充宽度 = `percentage`（已有计算属性，直接复用）。
2. 图标 / 文字颜色套 token（文件夹 `DHColor.primary`，文件 `DHColor.textFaint`）。
3. 抽取格式化逻辑 `formatBytes` 到设计系统或工具扩展（当前 `DiskItemRow` 与 `StatisticsView` 各有一份，属重复代码，合并为共享 `Int64.formattedByteSize`）。

验收：占用条宽度与百分比文字一致；长文件名 `lineLimit(1)` 截断正常；无障碍 `accessibilityValue` 保留。

### 阶段 4 — DiskUsageListView 容量总览头部

1. 列表上方新增容量总览卡片：左侧环形容量图（SwiftUI `Circle().trim` 或 macOS 14 Gauge），中间叠百分比；右侧「已用空间 / 可用空间 / 磁盘总量」。
2. 数据来源：复用最近一次根目录扫描产生的 `DiskSnapshot`（`totalSize` / `availableSize`，已用 = 两者之差）。若当前 ViewModel 未暴露该数据，需在 `DiskUsageViewModel` 增加只读派生属性（行为附加，需补单测）。
3. 四态（加载 / 错误 / 空 / 正常）视觉套 token。

验收：环形图比例与「已用/总量」一致；四态均有正确深色视觉；`DiskUsageViewModelTests` 增补容量派生属性测试。

### 阶段 5 — StatisticsView 图表配色

1. 折线 `LineMark` / 面积 `AreaMark` 由 `.blue` 改 `DHColor.primary` 及其透明度渐变。
2. 卡片背景 `Color.gray.opacity(0.05)` → `DHColor.surfaceSecondary`，圆角改 `DHRadius.lg`。
3. **`colorForCategory` 重写**：七大分类（应用程序/媒体/开发/文档/下载/系统/其他）由彩虹七色改为**主色明度梯度 + 中性灰**，例如：
   - 应用程序 = `primary`（最深参与度）→ 媒体 / 开发 / 文档 / 下载依次降低明度 → 系统 / 其他 = 中性灰。
   - 建议用一个有序数组按占比次序映射明度，避免散落 `switch` 硬编码（消除发散式变化坏味道）。
4. 饼图与分类明细列表的圆点颜色须与扇区一致。

验收：折线 / 饼图 / 明细三处主色一致；macOS 14+ 饼图与 13 折线降级逻辑保留；图例文案 "数据每日自动更新，最多保留 90 天历史记录" 等保留。

---

## 5. 验证与回归

### 5.1 构建与测试命令（来自 AGENTS.md）

```bash
xcodebuild \
  -project DiskHog/DiskHog.xcodeproj \
  -scheme DiskHog \
  -configuration Debug \
  -destination 'platform=macOS'

xcodebuild test \
  -project DiskHog/DiskHog.xcodeproj \
  -scheme DiskHog \
  -destination 'platform=macOS'
```

### 5.2 回归检查清单

- [ ] 权限引导四步骤文案逐字未变，授权检查交互正常。
- [ ] 两个 Tab 切换、激活态正确，无障碍标识符未丢。
- [ ] 磁盘占用列表占用条与百分比一致；下钻 / 返回 / 刷新行为不变。
- [ ] 容量总览环形图比例正确；四态视觉完整。
- [ ] 统计折线 / 饼图主色统一，分类明度梯度可区分，macOS 13 降级正常。
- [ ] 浅色 / 深色系统外观切换下颜色均可读（Asset Catalog Any/Dark 生效）。
- [ ] `xcodebuild test` 全绿；新增的容量派生属性、字节格式化合并均有单测覆盖。
- [ ] 同步更新文档：`README.md`、`docs/PROJECT_STRUCTURE.md`（新增 `DesignSystem/` 目录）、`docs/guides/architecture.md`。

### 5.3 风险与缓解

| 风险 | 缓解 |
|------|------|
| 硬编码颜色遗漏，明暗切换出现不可读 | 全局搜索 `.blue` / `.orange` / `.gray.opacity` / `Color(nsColor:` 逐一替换；以 Asset Catalog 收口 |
| 容量总览需要 ViewModel 暴露新数据，可能引入行为变更 | 仅新增只读派生属性，不改扫描逻辑；补充单测保证不变性 |
| 饼图明度梯度区分度不足 | 控制在 5 档明度 + 2 档中性灰内，相邻类别明度差≥15%，必要时辅以圆点+文字标签 |
| 固定窗口尺寸限制新头部空间 | 容量总览卡片高度控制在约 96px，列表区相应压缩；如超限则改为可折叠总览 |

---

## 6. 建议落地顺序与产出

1. 阶段 0（设计系统层）→ 2. 阶段 1（外壳/Tab）→ 3. 阶段 2（引导页）→ 4. 阶段 3（行内条形）→ 5. 阶段 4（容量总览）→ 6. 阶段 5（图表配色）。

每阶段独立提交，便于代码审查与回滚。阶段 0 是后续所有阶段的依赖，必须最先合入。设计稿（`designs/diskhog-redesign.design/`）作为视觉验收基准，逐页面对照。
```
