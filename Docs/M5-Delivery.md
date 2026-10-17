# M5 交付与终测记录

2026-10-17（America/New_York）。分支 codex/m5-vocabulary-review。此前授权的 M4 fast-forward main=dc78a57 已推送；本轮不合并 main、不建 PR。

## 实现

词汇本筛选、200ms 词形/释义搜索、预览、独立星标、确认删除、词典手动添加及全局词汇定位；播放器收藏同步刷新。原句回放复用 AVPlayer，句末暂停，手动 seek/离页取消旧回放。SRS 根据 interval/ease/repetitions/lapses 计算四档间隔，先揭示后评分，队列按真实到期时间排序；评分和 review_events 同事务，今日汇总及首页计数真实计算。Again 到短间隔重学，到期后重新进入队列。

正式 Resources/Lingoholism.icns 入库，显式 macOS Info.plist 声明 CFBundleIconFile=Lingoholism.icns。Finder icon provider 与关于页图标已检查；Dock 目视留用户。窄窗词汇表列宽和固定评分区已修正。为规避实测 SwiftUI LazyVStack 无障碍端点断言，字幕使用原生 List，时钟仅更新高亮背景；笔记保留原实现。

## 最终验证

- swift test：51 项、0 失败；本轮未新增测试。包含 SRT、索引、词典词形/短语、SRS、事务/重启/去重/星标删除、查词会话、真实 AVPlayer 隔离 WAV 原句回放。
- 最终 Release clean build 成功；Tools/build_app.sh 构建阶段固定签名 R2-Tools Dev，SHA-1 0EEE41C8B2328176C2A3AE2A1E805F97BD274857，strict/deep 校验通过。唯一正式入口 build/Lingoholism.app。
- 本轮前段 Debug 与 iOS 空 target 编译已通过；此次不改 iOS 功能。日志只有系统 TTS/Contacts 辅助服务警告，不作为测试失败；没有添加通讯录权限。
- 真实 M5 主链路此前通过：首页打开本地音频、字幕查词/真实 AI、保存、词形搜索、原声句末暂停、复习揭示/评分、到期变化、重启回读。没有将用户记录或服务正文入库到 Git。
- 本轮真实 R2 同步成功 3 条；首次打开失败，显式重试后双字幕加载，视频 7:36→8:05 推进。最终 Release 又检查列表末尾 22:30–22:34，原生 AX 可写滚动条达到 1，无断言。播放中手动滚动、恢复当前句跟随通过，最后暂停退出。
- 本地音频原生 List：真实鼠标行内点词未改变位置；空白点击跳至 74.640 秒；播放中滚动、回到当前句恢复跟随通过。原生 List 不再公开旧 LazyVStack 的 AXScrollToBottom，采用它公开的可写无障碍滚动条/滚动动作验证。
- 笔记：同签名隔离 QA 库生成 80 条测试笔记，调用仍公开的 AXScrollToBottom，滚动条达到 1，无断言。测试笔记未进入用户库；临时 QA 源码已恢复。
- 最终 Release 真实 DeepSeek 字幕查词返回本句解释；无注入服务，无 Keychain ACL/分区列表修改。
- 此前 Reduce Motion 实机开启流程、系统键盘导航 Tab/Space 搜索结果与星标可达通过；恢复系统原值。App 偏好恢复为原英语/中文均关、速度1.0、查词暂停/自动跟随/提醒均开，本轮最终播放器速度再次回读为1.00x。

## 截图与原型对照

最终原生 List 页面双尺寸在本机 QA/Captures/M5，40 张（含滚动页与复习问答/完成态），不提交真实素材截图。截图工具使用用户授权的本 App 只读快照到隔离库；复习状态仅在副本演练，视频为明确标注的缓存字幕布局预览，不能替代真实播放证据。

| 页面 | 1360×840 | 1100×700 | 对照结论 |
|---|---|---|---|
| L04 | ../QA/Captures/M5/L-04-video-1360x840.png | ../QA/Captures/M5/L-04-video-1100x700.png | 双列、控制条与320pt学习栏保留 |
| L06 | ../QA/Captures/M5/L-06-audio-1360x840.png | ../QA/Captures/M5/L-06-audio-1100x700.png | 左封面/控制、右原生字幕列表 |
| L07 | ../QA/Captures/M5/L-07-vocabulary-1360x840.png | ../QA/Captures/M5/L-07-vocabulary-1100x700.png | 全部列可见，302pt预览可滚动 |
| L08 | ../QA/Captures/M5/L-08-review-1360x840-revealed.png | ../QA/Captures/M5/L-08-review-1100x700-revealed.png | 长释义滚动，四档评分固定可达 |

## 留用户终测，不勾满

逐项结果见 M5-QA-Checklist.md。完整 VoiceOver、完整 IME、受控弱网、全屏、Dock 目视、GUI 实际删除留用户。工具没有纯指针移动接口，真实悬停接续未完成；R2 视频行内词点击/空白跳播未逐项单独复测（本地音频共用组件已实测）。首尾长词/换行全部视觉边界、原生 List 下完整键盘旁白遍历也未全部覆盖，不能把源码共用视作这些实测已通过。

原型演示统计、四档示例间隔不采用；优先真实数据和实际 SRS 计算。使用原生 List 规避崩溃，不擅改笔记布局。截图流首次 stdout/stderr 混流造成 PNG 解码失败，分离两流后40张全部保存；此问题是证据采集，不是 App 功能缺陷。本轮未发现新的可复现功能缺陷，没有继续修改功能逻辑。
