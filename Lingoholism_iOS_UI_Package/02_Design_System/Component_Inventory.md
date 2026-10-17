# iOS 组件目录 / 复用建议

| Component | 页面 | 参数 / 状态 | 实现要点 |
|---|---|---|---|
| AppTabBar | 全部 | currentTab, badge | 推荐原生 SwiftUI TabView；5 个主入口 |
| SectionHeader | Home / Library | title, action | 大标题与 See All 操作 |
| MediaCard | Home / Library | type, title, cover, difficulty, progress, duration | 横向卡与纵向卡复用基础模型 |
| FilterChip | Home / Library / Vocabulary | label, selected, count | 多个选项时横向滚动，不自动折两行 |
| ProgressStrip | Home / Review | current, total, streak | 统一品牌蓝色进度；支持 0/100% |
| VideoTransport | Video | playing, progress, speed, cc, fullscreen | 播放与字幕同步；hit area ≥44pt |
| AudioTransport | Podcast | playing, progress, speed, skipInterval | 限速显示、时间轴、后台播放状态 |
| TranscriptRow | Video / Podcast | timestamp, en, zh, active, starred | 逐词交互，中文可选，当前句滚动定位 |
| DictionarySheet | Video / Podcast / Vocabulary | word, ipa, meanings, examples, saved, audio | 支持 loading/error/saved，适配键盘/长文本 |
| VocabularyRow | Vocabulary | word, ipa, meaning, source, favorite | 单行发音/星标不误触整行进入 |
| ReviewFlashcard | Review | front/back, progress, speech | 点击显示答案；辅助读屏状态 |
| ReviewRatingBar | Review | Again, Hard, Good, Easy | 桌面一致：最终为四档，图中暂为三档 |
| SettingsRow | Settings（规格） | label, detail, toggle/value | 未独立出图，沿用系统偏好设置控件 |

## 视觉层级

1. **Primary**：当前媒体、当前字幕、当前复习卡。
2. **Secondary**：时间、英语程度、中文译文、来源信息。
3. **Action**：主要操作使用品牌蓝填充；星标用暖黄；Review 难度按语义色区分。
4. **Surface**：白色卡片 + 极轻边框 + 小幅阴影，避免大面积玻璃化和强烈渐变。

## 实现约束

- 图片里的手机边框、模拟时间 9:41 与硬件按钮不应写入 App 页面。
- “Home > Learn” 等自定义路由需与系统返回手势协同。
- 所有模拟字幕和词典数据均为示例内容，不得直接作为正式词典后端。
- 所有按钮应可访问，例：发音按钮的 VoiceOver label 为“播放 chaotic 发音”。
