# Lingoholism — macOS UI Design Handoff

**版本**：1.0 ｜ **日期**：2026-10-15 ｜ **设计方向**：Light / Calm / Native / Learning-first  
**交付对象**：macOS 客户端开发、前端开发、交互工程、测试与产品团队  
**参考源**：用户确认的 Lingoholism — Mac UI Concept 截图、后续交互原型的页面结构  
**规范性质**：**可开发的建议规范**。原始图片为概念效果图，并非可量取的 Figma 源文件；本文件中 pt 尺寸、间距、Token、断点与时长均为统一落地而制定的设计基线，须在真实窗口中走查确认。

## 00 / 一页读懂

**体验原则**：内容优先；观影不断流；查词不跳页；学习数据轻量呈现；沿用 macOS 熟悉的导航与反馈。

**界面清单（9 个交付视图）**

| ID | 页面 / 视图 | 路由 | 核心职责 |
|---|---|---|---|
| L-01 | 首页 Home | `/home` | 继续学习、筛选内容、本周热门、学习概览 |
| L-02 | 资料库 Library | `/library` | 收藏内容、学习进度、过滤与进入播放器 |
| L-03 | 播客 Podcasts | `/podcasts` | 节目推荐、最近更新、订阅入口 |
| L-04 | 视频学习 Player | `/watch/:id` | 视频、双语字幕、逐句字幕、学习侧栏 |
| L-05 | 字幕单词 Popover | Player overlay | 即时释义、音标、发音、例句、收藏 |
| L-06 | 播客播放器 Podcast Player | `/listen/:id` | 音频控制、同步逐句字幕、点词 |
| L-07 | 词汇本 Vocabulary | `/vocabulary` | 搜索、过滤、词条预览、星标和复习入口 |
| L-08 | 复习 Review | `/review` | 回忆、揭示答案、四档记忆反馈 |
| L-09 | 设置 Settings | `/settings` | 字幕、播放、学习习惯与应用信息 |

**MVP 依赖**：内容模型 → 字幕时间轴 → 词汇查询 → 收藏持久化 → 复习队列。UI 动画不应阻塞任何一步。

## 01 / 视觉 DNA

### 1.1 视觉关键词

- **浅色原生感**：白色主画布、轻灰蓝侧栏、弱边框、柔阴影；不采用高饱和大面积渐变。
- **克制蓝色强调**：选中侧栏、进度、可点击动作与单词高亮统一为蓝色语义。
- **高信息层级**：标题先于封面，封面先于元数据，学习行为始终可识别。
- **自然的细节动效**：以 160–280 ms 的过渡为主；不把整屏飞入或复杂 3D 效果用于高频交互。
- **macOS 语言**：SF Pro、系统标题栏、交通灯、圆角工具按钮与键盘快捷键。

### 1.2 核心颜色 Token

| Token | Hex | 用途 |
|---|---|---|
| `color.canvas` | `#F4F7FB` | 窗口外围 / 空状态浅底 |
| `color.surface` | `#FFFFFF` | 主内容区、卡片、Popover |
| `color.sidebar` | `#F6F8FB` | 左导航背景 |
| `color.surfaceSubtle` | `#F8FAFC` | 输入、面板、次级卡片 |
| `color.text.primary` | `#19253B` | 标题、内容 |
| `color.text.secondary` | `#59667B` | 正文补充说明 |
| `color.text.tertiary` | `#64748B` | 需可阅读的次级信息 |
| `color.text.placeholder` | `#8A94A8` | 占位提示 / 非关键装饰信息 |
| `color.border` | `#E8EDF4` | 分割线、描边 |
| `color.brand` | `#347FC9` | 进度、图形强调 |
| `color.brandText` | `#226BB4` | 浅底蓝色可读文字 / 链接 |
| `color.brandSolid` | `#226BB4` | 主按钮背景（白字 AA） |
| `color.brandSoft` | `#E9F2FF` | 选中行、Hover、词汇标签 |
| `color.success` | `#2F8B69` | 已保存、易记 |
| `color.warning` | `#A87932` | 较难记忆、提示 |
| `color.danger` | `#C45867` | 错误、再来一次 |
| `color.star` | `#E6AC34` | 星标收藏 |

**可访问性口径**：普通文字与背景对比度目标 ≥ 4.5:1；大字号文字目标 ≥ 3:1。`#8A94A8` 在白色背景上约 3.05:1，仅用于占位或非关键装饰；普通小字应使用 `#64748B`（约 4.76:1）或更深的文字色。主按钮白字采用 `#226BB4` 背景，不直接采用较浅的 `#347FC9`。

### 1.3 字体与排版

字体首选 `SF Pro Text / SF Pro Display`；中英文混排由系统回退到 `PingFang SC`；禁止在安装包中捆绑未经授权的 SF Pro 字体文件。数字计时使用等宽数字 `monospacedDigit()`。

| 角色 | 字号 / 字重 | 行高建议 | 典型场景 |
|---|---|---|---|
| Page Title | 27 pt / Semibold | 34 pt | 页面主标题 |
| Section Title | 15 pt / Semibold | 22 pt | 「继续学习」 |
| Card Title | 13 pt / Semibold | 18 pt | 剧集、播客标题 |
| Body | 12 pt / Regular | 18–20 pt | 说明、表格内容 |
| Supporting | 11 pt / Regular | 16 pt | 类型、日期、来源 |
| Caption | 10 pt / Medium | 14 pt | 时间、chip、状态 |
| Video Subtitle EN | 19 pt / Semibold | 27 pt | 居中逐词英文字幕 |
| Video Subtitle CN | 13 pt / Regular | 19 pt | 英文下方中文翻译 |
| Word Popover Title | 22 pt / Semibold | 28 pt | 单词表头 |
| Review Word | 38 pt / Semibold | 46 pt | 复习卡片主体 |

### 1.4 尺寸、圆角、间距与阴影

- **基准网格**：4 pt；推荐间距：`4 / 8 / 12 / 16 / 20 / 24 / 28 / 32 / 40 / 48`。
- **圆角**：工具按钮 `8`；搜索框 / Chip `10`；常规内容卡片 `12–13`；窗口与大浮层 `16–17`；强调卡片 `20` pt。
- **边框**：1 px 逻辑尺寸（HiDPI 在实际设备用系统绘制），推荐 `#E8EDF4`。
- **柔和阴影**：`0 8 24 rgba(32,52,89,.08)`（卡片悬停）；`0 20 50 rgba(24,42,70,.18)`（Popover）；不可叠加多层深色阴影。
- **图标**：SF Symbols，常规 `16–18 pt`，工具栏可用 `18–20 pt`，线性风格；图标与文字间距通常 `8–12 pt`。
- **可点击区域**：鼠标控件尽量不小于 `28×28 pt`；关键操作推荐 `32×32 pt` 或更大，键盘均可聚焦。

## 02 / macOS 窗口与响应式

### 2.1 设计基线（逻辑尺寸 pt）

| 属性 | 设计值 | 备注 |
|---|---|---|
| 设计窗口 | `1360 × 840` | 开发联调与回归基准 |
| 最小窗口 | `1100 × 700` | 不允许主要操作完全丢失 |
| 左侧导航 | `212` | 完整侧栏；窄窗口可缩为 64 |
| 顶部 Toolbar | `64` | 搜索、位置、通知与用户入口 |
| 主页面外边距 | 左右 `32`，上下 `28` | 可在紧凑窗口减至 24 |
| 视频学习侧栏 | `320` | 词汇 / 笔记 / 字幕三 Tab |
| 视频学习主列 | 剩余空间自适应 | 最小可见宽度建议 600 |
| 内容卡片水平间距 | `16` | 主页四列、资料库三列 |
| 单词弹窗宽度 | `314` | 内容高度自适应，建议上限 420 |
| 视频舞台比例 | 约 `1.95:1` 容器 | 视频素材 `AVPlayerLayer` 按原始比例 letterbox / fit；不拉伸 |

**平台约束**：macOS 标题栏交通灯优先交给 `NSWindow` 原生系统处理；概念图中的红黄绿点是视觉参考，不应在原生标题栏额外叠一套。常规内容使用 `NavigationSplitView` 或 `HSplitView`，复杂媒体与词汇弹窗建议由单一播放器协调器管理。

### 2.2 断点行为

| 当前内容宽度 / 窗口状态 | 行为 |
|---|---|
| `≥ 1360 pt` | 侧栏 212，首页继续学习四列，资料库三列，播放器词汇侧栏 320 |
| `1100–1359 pt` | 侧栏仍完整；正文 padding 可降至 24；内容网格按最小卡宽自适应 |
| `< 1100 pt`（用户缩放或未来扩展） | 侧栏收起为图标栏 64；视频学习侧栏改成可开关 Inspector，保证字幕不被压缩 |
| 高度不足 | 仅独立内容区垂直滚动；播放器控制始终可操作；Popover 自动重新定位 |
| 全屏 / Stage Manager | 填满可用安全区域；无自绘系统按钮冲突；保留退出方式 |

**文字溢出**：标题优先两行后省略；英文生词允许换行；音标不截断关键字符；超长词条在弹层内部滚动，不超出安全边缘。

## 03 / 组件库与状态定义

| Component | 默认 | Hover / Focus | Active / Selected | Disabled / Loading |
|---|---|---|---|---|
| `SidebarItem` | 无背景，次级文字 | 浅蓝底、2 pt 焦点边框 | 蓝灰底、蓝文字、加粗 | 透明度降低，不可触发 |
| `PrimaryButton` | 蓝底白字，10 pt 角 | 亮度微增、上浮 ≤1 pt | 蓝底压深 | 禁用变灰；加载 spinner 与文案保留 |
| `SecondaryButton` | 白底 1 pt 灰描边 | 浅灰蓝底 | 按下背景加深 | 无阴影 |
| `FilterChip` | 浅灰胶囊 | 灰蓝高亮 | 浅蓝底、蓝色标签 | 禁用不响应 |
| `SearchField` | 浅灰底、搜索图标 | 鼠标文字光标 | 焦点清晰描边、⌘K | 空查询显示最近内容 |
| `MediaCard` | 封面、标题、元数据、进度 | 封面放大 ≤1.03 | 点击进入播放 | 图片加载占位，不移位 |
| `TranscriptRow` | 时间轴 + EN + CN | 柔和灰蓝底 | 浅蓝行高亮 | 缺字幕提供说明 |
| `SubtitleWord` | 透明按钮，继承字幕排版 | 半透明蓝底 | 蓝色选词态 | 无查词结果展示回退操作 |
| `WordPopover` | 关闭 | N/A | Anchor 指向单词；内容可滚动 | loading、offline、not-found 明确状态 |
| `ReviewCard` | 显示单词与音标 | 轻微阴影 | 揭示释义和例句 | 完成后展示下一步 |

组件命名规范：`Lingo/Navigation/SidebarItem`、`Lingo/Media/ContinueCard`、`Lingo/Player/SubtitleWord`、`Lingo/Vocabulary/WordPopover`、`Lingo/Review/RatingButton`。控件应复用 Token 而非各页手写近似色值。

## 04 / 页面级设计说明

### L-01 · Home

**结构**：全局工具栏 → 欢迎 Banner（操作 CTA + 本周学习时间）→ 内容筛选 Chips →「继续学习」四列封面卡 →「本周热门」横向小卡 → 学习统计。

- 欢迎 Banner 背景为极浅灰蓝，不使用抢占主体的复杂插画；主 CTA 为继续最近观看内容。
- 内容卡封面建议 `3:2` 左右；封面内底部是 3 pt 学习进度线；卡片下依次为进度元信息、标题、内容类型。
- 4 列卡片随内容区域宽度压缩，但不低于合理图文可读宽度；窄窗口换成 3/2 列。
- 切换「美剧 / 播客 / 难度」应立即更新列表，不重置滚动位置到页面顶部。
- 无继续学习内容时展示空态「从一部喜欢的剧开始」与探索按钮。

### L-02 · Library

**结构**：标题与说明、导入入口、All / Continue / TV Shows / Podcasts 筛选、三列媒体卡网格。

- 卡片显示内容名称、学习标签、剩余时间与进度条；卡片全区域可点击。
- 「导入本地视频」首版如尚未实现，应显式标注 Beta 或隐藏；不得出现无响应按钮。
- 多于一屏使用容器滚动而非无限加载导致布局跳变；缺封面使用统一淡蓝灰占位。
- 空结果提供清空筛选入口；筛选状态由当前页面独立持有。

### L-03 · Podcasts

**结构**：主推播客横向 Featured 卡 → 最新 Episode 列表 → 每行快速播放。

- 推荐卡左侧正方形 Podcast Cover（建议 `158×158 pt`），右侧标题、内容简介和播放 CTA。
- Episode 行建议高度 `64–76 pt`，左侧图标 / 封面、右侧单独 Play 按钮，不混淆整行点击和播放。
- RSS 订阅、播放速度等高级功能可后续扩展；首版保留对应接口与可操作反馈。

### L-04 · Video Learning Player

**结构**：左主内容区 `availableWidth - 320 pt`，右学习侧栏 `320 pt`。左侧顺序：节目标题与模式控制 → 视频舞台 → 字幕列表；右侧：`Subtitles / Notes / Vocabulary` Tab。

- 视频：封面图只是空闲 / 演示态；实际播放使用真实视频视图，保留原视频比例，字幕控制在容器上层。
- 底部工具栏：上句、时间、后退 15s、播放/暂停、前进 15s、音量、速度、全屏；进度拖拽与播放时间同源。
- 英文字幕：约 19 pt，居中，单词独立命中；中文 13 pt，显示于下一行，可在设置中关闭。
- 下方 Transcript：行左对齐时间码，右侧 EN / CN；当前 Cue 浅蓝底，高亮随播放器更新。
- 视频与字幕应由**同一媒体时钟**驱动；`timeupdate` / AVPlayer 周期观察只改变高亮和时间，不能在每帧重建整个播放器。
- 点击某条字幕行跳至相应 cue 起点；点击行内单词打开词典 Popover，**阻止该点击事件继续触发行跳转**。
- 右侧 Tab `Vocabulary` 显示当前选词的词条和原句，`Notes` 显示可添加的时间码笔记，`Subtitles` 显示字幕语言与学习开关。

### L-05 · Subtitle Word Popover（最高优先级）

**尺寸与锚点**：固定宽 `314 pt`；内边距 `16 pt`；内容自然高度，建议最大 `420 pt`；Pop over 水平中心对齐选中单词，距单词约 `10–16 pt`。默认向上弹出；空间不足则向下翻转。左右距窗口安全边界至少 `16 pt`；箭头始终尽量指向目标单词中心。

**信息顺序**：
1. Head：单词原形 / 词组（22pt）+ 音标（11pt）+ 发音图标（26×26pt）+ 关闭。
2. 词性 Chip：adjective / noun / verb / phrasal verb 等。
3. 释义：中文主释义 → 英文定义，长定义可滚动。
4. Source sentence：英文原句 → 中文句译；当前词可标蓝色，保留标点。
5. Actions：「加入词汇本」主按钮 + 「查看详情」次按钮。已保存后主按钮变为成功态且幂等。

**事件时序 / 状态机**：

`idle → hovering → requesting → visible → saved / error → dismissed`

- `click word`：保留当前媒体播放状态（默认不自动暂停）；设置 `selectedCueID` 与 `selectedTokenRange`；先显示 Popover 框架与 loading，再异步查词。
- `query`：优先本地缓存 → 本地词典 / 联机词典 → 无结果回退；词组优先最长匹配（如 `figure out`），再退到单词；需正确处理 `it's`、`we're`、`gonna`、标点与中文字符。
- `audio`：点击发音只播放单词声音，不影响影视声道；需要有音频焦点冲突策略。
- `save`：更新 vocabulary store，按钮变成「已加入」，发出轻量 toast；不得生成重复卡片。
- `close`：点击空白、Esc、切换字幕、关闭窗口、切换页面均应关闭 Popover；Tab / VoiceOver 用户可从弹窗返回选词。
- `position`：滚动 / resize / 进入全屏时重新计算锚点；不可出现屏幕外弹窗。
- `offline`：允许已有本地结果照常显示；在线查不到时显示「暂无完整释义」并提供保存与重试，不杜撰定义。
- `selection`：在 Popover 展开期间，原词保持蓝色背景选中态；关闭后还原。

**辅助功能**：选词必须是具有 accessible label 的控件，例如「chaotic，查看单词解释」；Popover 有标题、焦点进入策略和 Escape 退出；发音按钮提供独立标签。

### L-06 · Podcast Player

**结构**：左侧播放器（封面、标题、Episode 信息、音频进度、快进退、速度）；右侧占余宽的逐句转写稿。

- 封面建议 `230×230 pt`；居中区域与右侧 Transcript 分栏。
- 当前 Cue 高亮，与音频时间同步；字幕单词行为复用 `SubtitleWord` + `WordPopover`，不能实现两套逻辑。
- 没有逐句时间戳时回退到分段稿，显示「暂不支持逐句同步」，仍可点击查词。

### L-07 · Vocabulary

**结构**：标题和 Add Word → `全部 / 待复习 / 星标` Filters + Search → 左主表格、右侧 302pt 学习与词条预览卡。

- 表格字段：Word（单词 + IPA）、Meaning、Source、Added、Star；行高 `56–60 pt`。
- 点击行只更新右侧 Preview；点击星标图标仅切换星标，不误触发行选择。
- 文本搜索建议按词头、词形变化、释义模糊匹配；输入 debounce `150–250 ms`，输入焦点与插入点不能丢失。
- 待复习数量必须来自实际数据；示意图中的 126 / 24 / 68% 是演示值，不应作为真实统计常量。
- 词条详情与选中状态跨播放器、词汇本同步。

### L-08 · Review

**结构**：顶部标题与剩余数量 → 进度条 → 大尺寸单词卡 →「显示答案」→ Again / Hard / Good / Easy 四档按钮。

- 默认态仅英文单词、词性、音标、发音；答题揭示后才显示释义、例句和翻译。
- `Space` 在无输入焦点时触发揭示；答题后可通过键盘 `1 / 2 / 3 / 4` 选择四档。
- 评价结果交给 SRS 服务计算下次复习时间，不把示意的 1 分钟 / 10 分钟 / 1 天 / 4 天硬编码为正式算法。
- 所有当天词卡完成时展示完成态与今日学习回顾；空队列展示继续学习入口。

### L-09 · Settings

**结构**：三个组——播放与字幕 / 学习习惯 / 应用信息；设置行为为标准 macOS Toggle / Picker / Row。

- 双语字幕开关即时影响播放器与转写稿，持久化到本地用户偏好。
- 默认速度提供 `0.75x / 1.00x / 1.25x / 1.50x`，播放器运行时生效。
- 若支持「查词时暂停」，默认关（不打断观看），并解释设置意义。
- UI Concept 版本号必须改成真实应用版本或构建号；没有开发完成的功能不伪装成可用。

## 05 / 交互规范与快捷键

| 触发 | 行为 | 反馈 / 边界 |
|---|---|---|
| Sidebar 点击 | 切换 Page | 选中态更新；核心数据不丢失 |
| `⌘ K` | 打开全局搜索 | 光标自动进入搜索框；Esc 关闭 |
| 字幕点击单词 | 打开查词 Popover | 不自动暂停；阻断字幕行跳转 |
| 字幕点击行空白 | Seek 到 Cue 起点 | 当前行变蓝，关闭旧 Popover |
| Player `Space` | Play / Pause | 输入焦点在表单时不响应 |
| Player `← / →` | 上一句 / 下一句 | 建议只在播放器焦点区生效 |
| Player `Shift + ← / →` | 后退 / 前进 15 秒 | 不干扰文本光标 |
| Review `Space` | 显示释义 | 仅初始卡面可用 |
| Review `1 / 2 / 3 / 4` | 再来 / 困难 / 良好 / 简单 | 仅揭示答案后有效 |
| Popover `Esc` | 关闭并恢复焦点 | 原选词按钮重新获得焦点 |
| 收藏生词 | 去重、同步词汇列表 | 显示成功提示约 2 秒 |

**焦点优先级**：模态弹窗 > 输入框 > 词条 Popover > 播放器 > 页面级快捷键。不得截获中文输入法组合键。

## 06 / 动画 Motion Specs

| 元素 | 时长 | 曲线与位移 | 注意 |
|---|---|---|---|
| 页面切换 | `220 ms` | opacity 0→1；Y `+6→0` | 列表滚动条不闪烁 |
| Sidebar hover | `160 ms` | 背景渐变、X ≤2 | 不改变布局宽度 |
| Media card hover | `220 ms` | 图片 scale `1→1.03` | 裁切在容器内 |
| Popover 打开 | `200 ms` | opacity + scale `.96→1`、Y `+8→0` | 锚点位置先算后动画 |
| Popover 关闭 | `120 ms` | opacity 1→0 | 保证焦点恢复 |
| Transcript 高亮 | `180 ms` | 背景色交叉淡入 | 不逐词触发强动画 |
| Toast | `200 ms` in / `160 ms` out | opacity + Y 8pt | 不遮挡视频控件 |
| 复习翻牌 | `240–360 ms` | 优先淡入揭示；可选轻 3D | Respect Reduce Motion |
| 进度条 | 与真实时间同步 | 不使用额外 spring | 播放器状态才是唯一真值 |

`prefers-reduced-motion` / macOS Reduce Motion 开启时：禁用位移、缩放与翻转；仅保留必要颜色和直接状态变化。交互动效应以 60 FPS 为优化目标，不作为固定性能承诺。

## 07 / 设计到代码的映射（建议 SwiftUI）

```text
LingoholismApp
└── RootWindowView
    ├── NativeTitlebar / ToolbarSearch
    ├── SidebarNavigationView
    └── ContentRouter
        ├── HomeView
        ├── LibraryView
        ├── PodcastsView
        ├── VideoLearningView
        │   ├── VideoPlayerContainer (AVKit)
        │   ├── SubtitleOverlayView
        │   │   └── WordTokenButton → WordLookupPopover
        │   ├── SyncedTranscriptView
        │   └── LearningInspectorView
        ├── PodcastPlayerView
        │   ├── AudioTransportView
        │   └── SyncedTranscriptView (reuse)
        ├── VocabularyView
        ├── ReviewSessionView
        └── SettingsView

Shared Services:
MediaPlaybackCoordinator / CueSynchronizationService /
DictionaryService / VocabularyRepository / ReviewScheduler /
UserPreferencesStore / OfflineCache
```

**推荐职责**：`AVPlayer` / `AVAudioPlayer` 提供媒体时间；`CueSynchronizationService` 根据时间定位当前 Cue；`DictionaryService` 负责词形归一、短语识别、查询和错误状态；`VocabularyRepository` 负责持久化与去重；`ReviewScheduler` 只根据学习结果计算间隔；视图层不持有 SQL 或媒体解码逻辑。

**技术细节**：
- `NSWindow` 原生标题栏与关闭 / 缩放行为保留；若透明标题栏，谨慎处理 traffic lights 与安全区域。
- `AVPlayer` 时间观察使用合理节流（例如 100–250 ms）并在销毁时移除 observer；高频进度更新不要使整个页面重新绘制。
- `NSPopover` 是原生实现选择，但如果需要跨字幕字符锚点的精确箭头和自定义弹簧动效，使用窗口内 anchored overlay 更可控；不采用可遮蔽字幕文字的系统默认提示框代替词典。
- 原型用到的影视封面和剧照仅用于设计参考；正式产品应取得授权或换用合法素材，不应直接把概念图中的影视画面当作已授权资产。
- SwiftUI Design Tokens 建议单一源维护；参见随包 `design-tokens.json`、`lingoholism-tokens.css`、`LingoDesignTokens.swift`。

### 7.1 数据契约建议

```json
{
  "SubtitleCue": {
    "id": "cue_00824",
    "startMs": 504000,
    "endMs": 508000,
    "english": "Look, it's chaotic right now, but we're gonna figure it out.",
    "chinese": "听着，现在一团糟，但我们会解决的。",
    "tokens": [{ "text": "chaotic", "start": 11, "end": 18, "lexemeId": "chaotic" }]
  },
  "VocabularyEntry": {
    "id": "v_chaotic",
    "lemma": "chaotic",
    "display": "chaotic",
    "ipa": "/keɪˈɑːtɪk/",
    "partOfSpeech": "adjective",
    "definitions": [{ "lang": "zh-CN", "text": "混乱的；杂乱无章的" }],
    "sourceCueId": "cue_00824",
    "sourceContentId": "the-bear-s1e1",
    "isStarred": true,
    "savedAt": "ISO-8601",
    "reviewState": "due"
  }
}
```

`tokens.start/end` 应明确采用何种 Unicode 索引约定（推荐 Swift `String.Index` 映射或稳定 token ID，而非直接假定 UTF-16 与 JS 字符索引一致）。正式后端应以 `contentId + cueId + tokenId` 关联来源，避免字幕刷新后选词失去锚点。

## 08 / 质量验收（QA）

### 8.1 视觉一致性

- [ ] 所有页面使用同一侧栏宽度、工具栏高度、文字层级与语义色。
- [ ] 按 `1360×840 pt` 对照概念图进行视觉走查；在 `1100×700 pt` 仍能使用全部关键操作。
- [ ] 窗口 resize 与全屏无布局闪跳、按钮遮挡或内容溢出。
- [ ] 不同封面长宽比均保持不拉伸；加载和失败状态不会跳布局。
- [ ] 常规正文达到 WCAG AA 对比度；光标焦点始终可见。

### 8.2 高频交互

- [ ] 点击英文字幕单词，在其附近弹出词典，而非触发 Seek。
- [ ] 屏幕上边缘 / 右边缘单词均能成功弹出，卡片完整可见。
- [ ] 点击外部、Esc、切换 Cue 和 resize 时 Popover 正确更新或关闭。
- [ ] 查词中 / 成功 / 离线 / 无结果 / 查询失败有独立状态，错误不会假造释义。
- [ ] 同一词连续收藏不产生重复记录；播放器与词汇本数据同步。
- [ ] 时间码、Transcript 行高亮与媒体真实时间一致，暂停 / 拖动 / 倍速正常。
- [ ] 中英字幕切换后布局稳定，中文可正确换行。
- [ ] `⌘K`、Space、Esc 等快捷键不影响文本输入框和中文输入法。
- [ ] Review 的 Again / Hard / Good / Easy 只有在揭示答案后可选，计数准确。
- [ ] 读屏能访问字幕单词、弹层标题、音频发音、复习评分控件。

### 8.3 性能、离线与测试设备

- [ ] 播放 / 字幕滚动 / Popover 同时发生时，没有可感知主线程卡顿。
- [ ] 已缓存字幕、词条与收藏在离线状态可用；查询失败可恢复。
- [ ] 对长英文词、混排中文、单词带撇号、多人台词与缺少翻译的字幕进行测试。
- [ ] 验证深色系统外观下不会出现不可读内容；本版可明确只支持浅色外观，深色主题为后续迭代。
- [ ] 在 Intel / Apple Silicon、Retina 缩放、Stage Manager / 全屏环境进行基本回归。

## 09 / 资源与交付边界

| 资源 | 内容 | 交付 |
|---|---|---|
| 原始参考 | 用户选中的概念 UI 截图 | `reference-concept.jpeg` |
| 规范文档 | 页面、设计系统、尺寸、交互、动画、验收 | 本 Markdown 和 PDF |
| Design Tokens | 单一 JSON 色彩 / 字体 / 间距 / 圆角 / 动效 | `design-tokens.json` |
| Web Tokens | 供 Web / Electron / Tauri 参考的 CSS 变量 | `lingoholism-tokens.css` |
| SwiftUI Tokens | SwiftUI 颜色与布局值声明 | `LingoDesignTokens.swift` |
| 验收清单 | 可逐项打勾的功能清单 | `QA_CHECKLIST.md` |
| 演示数据 | Cue 和 VocabularyEntry 数据示例 | `sample-data.json` |

**非本次产物**：像素级 Figma 可编辑组件库、真实影视视频素材授权、后端 API、词典授权、正式复习算法、实际存储迁移、打包好的 macOS App。需在后续开发阶段分别落实。

## 10 / 工程实施顺序

1. **Foundation**：窗口、Sidebar、Toolbar、Tokens、通用卡片与控件状态。
2. **Media**：视频 / 音频播放与 Cue 同步；完成 Play/Pause/Seek/Speed 和 Transcript。
3. **Vocabulary Core**：字幕 Token 命中 → 锚点 Popover → 查询 → 保存 → 跨页面同步。
4. **Learning Flow**：词汇表筛选、复习引擎接口与基本统计。
5. **Polish & QA**：动效、可访问性、离线状态、边界尺寸、性能与视觉回归。

**可交付判定**：用户能从首页进入内容，边看 / 听边点击字幕查词，完成保存，返回词汇本检索并进入复习，且这条主线不依赖演示硬编码数据。

---

*Lingoholism / Design Handoff v1.0 — Design proposal derived from a concept image. All numeric specifications are recommended implementation values and should be approved in a real macOS build.*
