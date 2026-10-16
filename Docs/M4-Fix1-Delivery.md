# M4 修复轮1 · 2026-10-16

继续在 `codex/m4-word-lookup` 开发；不新建分支、不合并main、不建PR、不进入M5。唯一正式入口为 `build/Lingoholism.app`（Release / arm64），固定身份 `R2-Tools Dev`；Debug / Release clean build及strict/deep签名校验通过。

## 完成内容与裁决

1. 首页继续学习、本周热门和资料库仍共用ContentTile。封面1.5比例、标题36pt（最多两行）、标签24pt、进度36pt、状态24pt、操作32pt固定占位；没有警告、未知进度或R2无本地操作也保留对应行高。百分比、剩余时间、难度、编辑/移除/重定位均保留。
2. 来源R2蓝／本地灰，视频蓝／音频浅绿，分类中性（含未分类），缺字幕/文件缺失采用浅警示底深色字。颜色全部来自既有tokens。按白色卡底与alpha合成计算，文字对比度分别为4.86、5.41、13.28、13.10:1，均达到4.5:1。
3. 用户本轮新规则覆盖旧L-05默认不停播：默认查词暂停改为开启，已有明确保存的false仍保留。完整词卡记录播放状态与手动操作版本；关闭仅在同一媒体播放页且没有手动操作时恢复，资格消耗一次。换词转交暂停会话，不产生短暂的play/pause脉冲。设置关闭时整条链不干预播放。
4. Space与控制条均通过toggle增加手动版本；词卡内Space正常控制播放，输入框行为保持。切页、换媒体主动取消恢复资格。外部点击在mouse-up动作提交后处理，并校验查询代际，避免导航前恢复一瞬间或误关新词卡。
5. 三处字幕共用400ms本地悬浮查询，最长短语与点击共用DictionaryWorker。悬浮只查ECDICT，不读Keychain、不请求AI、不触发seek/pause，不设置键盘焦点。小卡含词条、音标（缺失诚实说明）、简明释义及系统en-US发音；未收录显示“词典未收录”。点击升级完整词卡，遵守新暂停会话。
6. 小卡使用单词/短语、12pt连接通道与卡片作为同一指针区域，使发音按钮可达；指针离开该区域、滚动、换句、来源移除、窗口失去key状态时清除，取消未完成悬浮任务；同一短语内移到另一个词保持卡片。没有新增循环动画。

## 测试与真实GUI

最终 **37项测试 / 0失败**，包含原28项及9项新增。日志：[tests.txt](/Users/yuming/Documents/Codex/macos/Lingoholism/QA/M4-Fix1/tests.txt)。

新增6项暂停会话测试涵盖：播→开→关恢复且仅一次、停→开→关仍停、手动操作（包括两次操作回到原值）、切页/换媒体取消、换词转交、设置关闭。另新增悬浮400ms延迟/快速离开取消/纯本地/升级、缓存零Keychain及新句请求、220/260/404pt三宽度四种来源/类型/状态卡片等高测试。

| 组合 | 真实音频GUI结果 |
| --- | --- |
| 播→打开→关闭→恢复播 | 约83.2秒播放，点词后85.97秒显示“播放”按钮（已暂停），Esc后86.6秒显示“暂停”按钮并继续推进 |
| 停→打开→关闭→仍停 | 约82.97秒打开、Esc关闭，播放按钮与位置保持 |
| 弹窗期间手动Space→关闭 | 播放打开后自动暂停，Space播放、再Space暂停、Esc关闭，约108.72秒仍为暂停；没有被原始恢复意图覆盖 |
| 切页关闭→不恢复 | 约108.77秒播放打开词卡后暂停，点首页，再返回同一音频，仍108.77秒且显示播放按钮（暂停态） |

以上是Debug正式App实测；真实媒体未移动、字幕未修改。验收的实际播放时长与AI缓存按正常路径进入本地数据，未删除用户记录。

## AI缓存真实复核

本轮真实Debug构建成功收到DeepSeek解释（未使用注入假服务代替）：

- `it's`在1:30附近原句首次返回解释，关闭后同词同句再次打开显示“来自本地缓存”。
- `and`在1:47附近原句经历loading并返回解释；换到1:53附近另一原句，重新loading并返回不同的语境解释；该句再次打开同样显示缓存标记。
- 正式路径为 `select → DictionaryWorker.match → explain → store.cachedExplanation`。缓存查询仍用 `ContextCacheKey.make(规范化lemma, 精确原句)`，存取键一致，写入固定模型；命中后设置 `.ready(cached:true)` 并立即return。Keychain和网络调用均在return之后，因此这次命中的查词链不会新增这两类调用。
- “零Keychain/网络”结论依据真实UI缓存标记与上述正式代码分支审查；未做系统级网络抓包，不能据此宣称整个App无其他资料库同步。新增注入计数测试也覆盖该分支，但不作为真实服务通过的替代证据。

本轮未发现缓存键或显示标记缺陷，没有重写缓存算法。此前M4真实AI未验证的历史记录，由本轮以上新增证据补充。

## 截图与原型对照

全部截图位于本机忽略目录 `QA/Captures/M4-Fix1/`，使用实际5条混排资料库及真实进度的只读快照，不使用原型示意数字。长页面提供首屏及滚动位置，便于核对封面与各信息行。

| 页面 | 1360×840 | 1100×700 |
| --- | --- | --- |
| 首页继续学习 | [卡片全行](/Users/yuming/Documents/Codex/macos/Lingoholism/QA/Captures/M4-Fix1/L-01-home-1360x840-scroll-35.png) | [卡片全行](/Users/yuming/Documents/Codex/macos/Lingoholism/QA/Captures/M4-Fix1/L-01-home-1100x700-scroll-35.png) |
| 首页本周热门 | [滚动图](/Users/yuming/Documents/Codex/macos/Lingoholism/QA/Captures/M4-Fix1/L-01-home-1360x840-scroll-65.png) | [滚动图](/Users/yuming/Documents/Codex/macos/Lingoholism/QA/Captures/M4-Fix1/L-01-home-1100x700-scroll-65.png) |
| 资料库 | [首屏](/Users/yuming/Documents/Codex/macos/Lingoholism/QA/Captures/M4-Fix1/L-02-library-1360x840.png)、[信息行](/Users/yuming/Documents/Codex/macos/Lingoholism/QA/Captures/M4-Fix1/L-02-library-1360x840-scroll-40.png) | [首屏](/Users/yuming/Documents/Codex/macos/Lingoholism/QA/Captures/M4-Fix1/L-02-library-1100x700.png)、[信息行](/Users/yuming/Documents/Codex/macos/Lingoholism/QA/Captures/M4-Fix1/L-02-library-1100x700-scroll-40.png) |
| 视频悬浮短语work with | [悬浮卡](/Users/yuming/Documents/Codex/macos/Lingoholism/QA/Captures/M4-Fix1/L-01-video-1360x840-hover.png) | [悬浮卡](/Users/yuming/Documents/Codex/macos/Lingoholism/QA/Captures/M4-Fix1/L-01-video-1100x700-hover.png) |
| 播客悬浮短语of course | [悬浮卡](/Users/yuming/Documents/Codex/macos/Lingoholism/QA/Captures/M4-Fix1/L-02-audio-1360x840-hover.png) | [悬浮卡](/Users/yuming/Documents/Codex/macos/Lingoholism/QA/Captures/M4-Fix1/L-02-audio-1100x700-hover.png) |

对照原型保留白色卡片、蓝色强调、原比例封面、原页面结构；本轮按用户要求新增标签和悬浮小卡，覆盖原型灰色纯文字元数据与旧默认不停播规则。

视频截图是明确标注“缓存字幕预览 · 未连接媒体（QA）”的真实R2字幕，仅验证小卡布局与短语范围，黑色舞台不冒充真实视频画面；播客使用实际本地音频及双字幕。QA预览冻结自己的时钟，不改正式播放器的时钟逻辑。没有伪造AI解释或统计数据。

## 未验证 / 残余风险

- CUA真实指针拖动测试返回noWindowsAvailable；悬浮截图为同一组件的程序化hover入口。实际鼠标快速划过、离开/移入发音按钮、滚动/换句瞬间以及全屏的完整交互仍需用户复测，未把截图和注入测试说成真实指针通过。
- 新的暂停会话真实GUI四组合在本地音频通过；视频同源共用，但本轮未重复完成真实R2视频播放与切媒体的GUI组合。换媒体取消恢复有单元测试及正式调用路径证据。
- 未人工听辨TTS音色，也未复验完整VoiceOver/IME或长时间性能；没有更改原系统安全保护或Keychain ACL来处理历史签名授权问题。

R2-Tools及设计包未改，R2-Tools仍零跟踪，密钥、真实索引、媒体、字幕、用户数据库与截图均未进Git。临时固定签名QA App完成截图后已移入废纸篓，build下只留正式Lingoholism.app。
