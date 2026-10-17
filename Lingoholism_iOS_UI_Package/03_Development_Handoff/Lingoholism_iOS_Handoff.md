# Lingoholism · iOS UI 设计开发交接

> 版本：v1.0 ｜ 交付日期：2026-10-17 ｜ 平台：iOS（iPhone 优先）｜ 基础参考：此前确认的 Lingoholism macOS UI。
>
> 交付状态：**6 张已绘制的高保真 iOS 视觉稿 + 功能规格 / 状态说明**。它们是概念渲染图，不是 Figma/Sketch 可编辑组件、最终像素标注或已开发应用。

## 01. 设计目标

延续桌面版 **浅色、留白、柔和蓝色强调、轻阴影与圆角卡片** 的视觉语言。iOS 不照搬 macOS 左侧导航，而将主要功能归入底部五个 Tab：Home / Library / Learn / Vocabulary / Review；播客通过首页筛选与 Library 进入；Settings 从个人头像/账户入口进入。**导航形式改变，功能目标不减少**。

核心闭环：**发现媒体 → 视频/播客学习 → 点击字幕查词 → 收藏单词 → 词汇本管理 → 间隔复习 → 继续学习**。

## 02. 已出图的 6 个页面（交付图片）

| ID | 页面 | 文件 | 关键能力 |
|---|---|---|---|
| 01 | Home | `01_Screens/01_Home.png` | 搜索、内容分类、继续学习、学习 streak、推荐 |
| 02 | Library | `01_Screens/02_Library.png` | 内容检索、视频/电影/播客筛选、收藏、下载视图、进度 |
| 03 | Video + Word Sheet | `01_Screens/03_Video_Word_Sheet.png` | 视频播放、双语字幕、逐词点击、释义底部弹层、加入词汇本 |
| 04 | Podcast + Transcript | `01_Screens/04_Podcast_Transcript.png` | 封面、播客播放、同步双语逐句字幕、笔记入口 |
| 05 | Vocabulary | `01_Screens/05_Vocabulary.png` | 搜索、筛选、发音、星标、复习入口、添加单词 |
| 06 | Review | `01_Screens/06_Review.png` | 今日任务、进度、记忆卡、难度评级 |

图中示例媒体海报、人物、品牌图标仅为视觉概念素材。产品接入时必须替换成拥有合法使用权的图片和真实节目元数据。

## 03. 页面逐项规格

### 01 — Home
- **布局：** 顶部品牌/头像 → 搜索 → 媒体种类与英语等级筛选 → 连续学习条 → Continue Learning 横向卡片 → Popular This Week → Featured。
- **点击：** 搜索进入搜索结果；类型/等级 filter 改变数据集合；继续学习直接打开对应 episode，继承上次时间轴进度；卡片打开详情或播放器；streak 展示每日学习进度。
- **状态：** 默认、加载中、无匹配内容、无历史进度、离线/请求失败、内容多时横向滚动。

### 02 — Library
- **布局：** 顶栏 + 加入内容入口 → Search → All/TV Shows/Films/Podcasts → Sort/Downloaded/Favorites → Continue Watching & Listening → My Library。
- **点击：** 筛选/排序、打开/继续播放、收藏、查看下载内容、长按或 … 菜单提供详情与移除收藏操作。
- **状态：** 空库、无收藏、无下载、已下载、下载失败、媒体不可用。
- **边界：** 对“Add Content”的真实导入方案，需与现有 macOS 功能及 iOS 文件权限统一。视觉稿只是入口，不代表服务端上传 API 已实现。

### 03 — Video Player + Word Sheet
- **布局：** 返回与片源信息 → 16:9 视频区 → CC、时间轴、15s、播放/暂停、倍速、全屏 → Subtitles/Notes/Vocabulary 分段 → 自动同步逐句字幕。
- **点词交互：** 英文字幕每个可点击词需要有 hit target；点词选中蓝色高亮；从屏幕底部弹出可手势下拉关闭的词典 Sheet，包含 `word / IPA / 发音 / 词性 / 英文释义 / 中文释义 / 来源例句 / Add to Vocabulary / 收藏状态`。
- **播放器与 Sheet：** 点词打开弹层时建议暂时暂停视频（建议方案，**须产品确认**）；关闭后保持原播放位置，不强制恢复播放；若字词已保存，按钮显示 Saved，可撤销。
- **字幕交互：** 点击时间戳跳转并高亮对应句；自动随播放定位当前句；支持切换英文/中英双语（依 Mac 已有功能）；有字幕缺失时提供明确状态，不假装已翻译。
- **状态：** 加载、缓冲、暂停、播放、无字幕、点词中、查词加载、查词失败、已收藏、全屏横屏。

### 04 — Podcast Player
- **布局：** 顶部返回/分享/下载入口 → 封面与标题 → 时间轴、15 秒跳转、倍速、播放 → Transcript/About/Notes → 同步逐句字幕。
- **行为：** 逐句点击 seek；点任意英文单词复用视频词典 Sheet 组件；查看详情或笔记时保持当前播放进度；可切换字幕显示方式。
- **状态：** 播放/暂停、下载/已下载、无文本稿、笔记为空、网络不可用。

### 05 — Vocabulary
- **布局：** 搜索、Add Word → All / To Review / Starred / 来源筛选 → 复习进度卡 → 单词行列表。
- **单词行：** 单词 + IPA + 发音按钮 + 一句短释义 + 中文释义 + 内容来源 + 星标 + 详情箭头。
- **点击：** 点单词打开详情，点扬声器只朗读，点星标切换收藏，长按菜单提供复制、移除和查看原句，Review Today 进入待复习队列。
- **状态：** 全部、待复习、已收藏、搜索无结果、详情、首次空状态。

### 06 — Review
- **布局：** 今日应复习数量 + 完成进度 → streak → 卡片堆叠 → 难度反馈。
- **交互：** 先显示单词及读音，可点卡片 reveal 含义与原句，再按记忆难度评分、进入下一词；完成后展示总结和返回词汇本操作。
- **重要冲突：** 当前 iOS 图仅显示 **Again / Good / Easy 3 档**，此前 macOS 交互原型是 **Again / Hard / Good / Easy 4 档**。鉴于“功能要求一致”，**开发时保留 4 档评分逻辑**；需补绘 iOS 四档按钮排版（建议 2×2）后再冻结 Review 视觉稿，不能直接少实现 Hard。
- **状态：** 未揭晓、已揭晓、正确/错误/难度反馈、下一题、学习完成、无待复习。

## 04. 已定义但尚未绘制独立高保真 iOS 图的页面

下列能力存在于 Mac 原型或 iOS 功能流程中，但**不属于这次 6 张已出图页面**，不得宣称已经像素级设计完成：

1. **Podcasts 发现 / 分类页：** 从 Home/Library 筛选进入，含节目、剧集、订阅入口；建议沿用 Library 卡片体系。
2. **Settings / Profile：** 从头像进入，双语字幕开关、自动连播、默认速度、学习习惯、提醒、账户与关于。
3. **单词独立详情页：** 可从词汇本条目进入，完整释义、发音、例句、来源与保存状态；与播放器词典 Sheet 复用 WordDefinition 组件。
4. **视频无 Sheet 默认态 / 全屏态：** 目前只有“点词弹层打开”的视觉稿，播放器完整控件需要状态补稿。
5. **Notes 编辑与历史、Search Results、空状态、导入流程、复习完成页：** 本交付提供行为规格，未独立绘图。

**交付边界：** 以上状态均在 `03_Development_Handoff/Screen_State_Matrix.csv` 中标记为 `Spec-only / Needs visual`，待视觉确认后才能视为最终 UI。

## 05. 导航与业务流程

```mermaid
flowchart TD
    A[Home] --> B[Library / Podcasts]
    A --> C[Video or Podcast Player]
    B --> C
    C --> D{Tap English Word}
    D --> E[Dictionary Bottom Sheet]
    E --> F[Save to Vocabulary]
    F --> G[Vocabulary List]
    G --> H[Review Queue]
    H --> I[Again / Hard / Good / Easy]
    I --> J[Review Complete]
    C --> K[Notes]
    A --> L[Profile / Settings]
```

- Tab 入口：Home、Library、Learn、Vocabulary、Review。
- “Learn” 可指向当前播放内容或学习入口，需要确认首次进入无播放历史时的落地页。
- 返回时应保留当前筛选与滚动位置；播放器路由保留内容 ID、剧集 ID、播放进度。
- 将“已收藏单词”与“复习状态”作为同一数据实体的不同属性，避免词汇本重复保存。

## 06. 设计系统（建议值 / 单位 pt）

| 维度 | 建议值 | 使用说明 |
|---|---:|---|
| 页面水平边距 | 20 pt | 小设备按宽度自适应 |
| 基础 spacing | 4 pt | 8 / 12 / 16 / 24 pt 为主 |
| 卡片内边距 | 16 pt | 首页进度条 / 复习统计卡 |
| Card 圆角 | 18 pt | 列表模块 / 内容卡 |
| 输入框圆角 | 14 pt | 搜索输入 |
| Sheet 顶部圆角 | 26 pt | 字典底部弹层 |
| 最小点击热区 | 44×44 pt | 词、星标、播放等要有足够热区 |
| 搜索框高度 | 48 pt | 可放大字号 |
| 主按钮高度 | 48 pt | 允许 Dynamic Type 增高 |
| 品牌蓝 | `#1769E8` | 焦点、链接、按钮 |
| 背景 | `#F7F9FC` | 页面画布 |
| 主要文本 | `#142344` | 大标题、正文重点 |
| 分隔线 | `#E5EBF4` | 轻薄边线 |

字体：优先 iOS 系统 SF Pro，中文使用系统回退字形；字号建议 large title 32、section 20、body 16、secondary 14、caption 12。 **这些是对概念图的开发建议，不是 Figma 逐像素量测值。** 结构化参数在 `02_Design_System/design-tokens.json`，SwiftUI 示例在 `LingoholismTheme.swift`。

## 07. 动效与手势

| 事件 | 建议动效 | 注意事项 |
|---|---|---|
| 点击底部 Tab | 系统原生切换，150–250ms 感知 | 遵守系统导航行为 |
| 点击字幕词语 | 蓝色高亮 + Bottom Sheet 进入，约 250–350ms | 同步 VoiceOver 标签 |
| 收藏单词 | 轻微图标反馈 + 状态文案变化 | 不能仅依赖颜色反馈 |
| 跳转字幕 | 当前行平滑滚入可视范围 | 用户手动滚动时暂停自动追踪 |
| Review 下一卡 | 水平/淡出过渡，200–300ms | Reduce Motion 改为无动画切换 |
| 播放/暂停 | 即时状态变化，控制区域短时显隐 | 不能遮挡正在展示的字幕 |

## 08. iOS 工程建议

- 使用 SwiftUI `TabView`、`NavigationStack`、`sheet`/`presentationDetents`、`safeAreaInset`；视频用 AVKit（实现选型仍需工程确认），读词使用统一词典组件。
- UI ViewModel 按 Home / Library / Player / Vocabulary / Review 分模块，业务状态不要写死在 View 中。
- 适配 iPhone SE 级别窄屏、较大尺寸 iPhone，支持文字放大、VoiceOver、减弱动态效果、低对比度检查。
- 优先采用系统控件承载键盘、文本输入、弹层与无障碍交互，避免直接把当前 iPhone Mockup 图片当成 UI 背景。
- 视频字幕需保持播放时间同步；翻译与原文句子成对存储；点击字幕词条应该能回溯到原媒体和 timestamp。
- 加入词汇本需要提供重复检测与失败重试；复习进度显示来自真实数据而不是 UI 示例数字。

## 09. QA 与产品待确认项

- [ ] iOS Review 评分保留 Hard 档，补充 4 档视觉稿。
- [ ] 明确播放器点词后是否自动暂停，以及关闭弹层是否恢复播放。
- [ ] 确定 Learn Tab 首次进入无播放记录时展示什么页面。
- [ ] 明确 iOS 本地媒体导入/缓存/下载支持范围。
- [ ] 补充 Settings、Podcasts 发现、Word Detail、Notes 等页面视觉稿。
- [ ] 确定深色模式、iPad 支持范围和最低 iOS 系统版本。
- [ ] 校验实际节目封面使用授权与品牌 LOGO 正式文件。
- [ ] 使用真实字幕与多语言长文本检验所有组件。

## 10. 交付物与授权说明

- `01_Screens/`: 6 张 941×1672 概念图（包含手机外框与展示背景，不是按点切好的屏幕截图）。
- `02_Design_System/`: Tokens JSON + SwiftUI 建议主题 + 组件定义。
- `03_Development_Handoff/`: 页面状态矩阵、交互清单、QA Checklist、交接说明。
- `04_Preview/`: 可离线预览的 HTML / 概览图 / PDF。
- `05_Reference/`: 用户选定的 Mac 视觉参考。

**不包含**：Figma/Sketch 源文件、逐层可编辑的 PSD、原始矢量 LOGO、媒体授权素材、真实视频/字幕、可编译运行的完整 SwiftUI App、后端 API 或数据同步实现。
