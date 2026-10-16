# Lingoholism · Implementation Brief for Codex / Engineering Agent

目标：根据 `Lingoholism_Design_Handoff_v1.0.md`，将已确认的浅色、原生感 macOS UI 实现为可运行的 Lingoholism 客户端。以下为工程交付约束；不要把 HTML 展示原型中的模拟内容当作生产级后端能力。

## 先读

1. `Lingoholism_Design_Handoff_v1.0.md`：唯一 UI / UX 参考文档。
2. `design-tokens.json`：颜色、字阶、尺寸、圆角、动效来源。
3. `LingoDesignTokens.swift`：SwiftUI 常量映射。
4. `sample-data.json`：播放器 Cue 与词汇数据结构样例。
5. `QA_CHECKLIST.md`：验收条件。
6. `reference-concept.jpeg`：视觉参考；比例与测量以 handoff 为准。

## 总目标

保留 9 个设计视图，macOS 原生系统标题栏、Sidebar、Toolbar，UI 以 `1360×840 pt` 为主要验收窗口；布局在 `1100×700 pt` 不失效。播放器支持带时间戳字幕同步，字幕英文单词可点击展开锚定词典 Popover，显示音标、释义、原句、发音与收藏；收藏写入本地持久化词汇本，用户可复习生词。

## 施工顺序

1. 检查当前仓库语言、框架、最低 macOS 版本和现有路由。不要推倒已有可用架构。
2. 引入语义 Design Tokens；建立窗口、Sidebar、Toolbar、Button、Chip、MediaCard、SearchField 复用组件。
3. 建立 Home / Library / Podcasts / Vocabulary / Review / Settings 页面骨架，先采用 mock repository 注入数据。
4. 用单个播放协调器实现真实 `AVPlayer` 和字幕 Cue 时间轴（音频同理）。保留播放状态，不因选词重建播放器。
5. 统一封装 `SubtitleWordToken` 与 `WordLookupPopover`；实现词组 / 缩写处理、键盘焦点和浮层位置夹取。确保单词点击不会触发字幕行 Seek。
6. 注入 `DictionaryService`、`VocabularyRepository` 和 `ReviewScheduler` 接口；本地缓存与同步状态保证 UI 可测试。
7. 接入 Settings 状态持久化、空态 / 异常态、Reduce Motion、VoiceOver，并运行 QA 清单。

## 组件接口（建议，不强制命名）

```swift
// Pseudocode: adjust to repository conventions.
protocol CueTimeSynchronizing {
    func activeCue(at time: TimeInterval) -> SubtitleCue?
}
protocol DictionaryLookingUp {
    func lookup(lexeme: String, context: String) async throws -> WordDefinition?
}
protocol VocabularyStoring {
    func upsert(_ entry: VocabularyEntry) async throws
    func contains(lemma: String) async -> Bool
}
protocol ReviewScheduling {
    func grade(wordID: String, rating: ReviewRating) async throws
}
```

## 字幕单词浮层硬性验收

- 点击 English token → `requesting` → `visible`，若缓存存在则近乎即时显示。
- 宽度 314 pt；默认上方、空间不足下方；随窗口改变安全定位。
- 点击句中 token 不跳转播放位置；点击整行空白才 Seek。
- 默认**不暂停**当前播放；查词过程不能导致播放器重启。
- 收藏为幂等 Upsert；保存后更新按钮、词汇本与复习数据源。
- 点击外部、Esc、切换 Cue 或离开页面关闭浮层。
- loading、not-found、offline、error 均有专属 UI，禁止生成虚假词义。
- VoiceOver 提供可发现的 label 与独立发音动作。

## 不要做

- 不把示意数字 `126 / 24 / 68%` 硬编码成实际统计。
- 不在真实 macOS titlebar 上自行覆盖一套红黄绿系统按钮。
- 不拉伸视频画面或封面来填充容器。
- 不因为字幕时钟每 100ms 更新而使整个应用树重建。
- 不捆绑受限制字体，也不未经授权复用真实影视剧照。
- 不省略键盘导航、离线状态、长单词和中文混排测试。

## 完成定义

可以从 Home → Video → 点击字幕词 `chaotic` → 查看释义 → 保存 → Vocabulary 搜索该词 → Review 揭示答案并评分。以上主链路在真实应用中完成，有状态同步，窗口缩放、Esc 和 VoiceOver 使用正常。
