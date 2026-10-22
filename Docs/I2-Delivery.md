# I2 播放、查词与 R2 自动缓存交付

日期：2026-10-18。分支：`codex/i2-player`。基线提交：`7d0f544fdac510817a8de600107ac1ea813c407a`。

I1 已按本轮授权 fast-forward 到 main 并推送，`git ls-remote` 回读一致。本轮 I2 **尚未提交、未推送、未创建 PR、未合并**。代码和证据交付后停下，等 Muse GUI 点验、用户真机验收及明确收尾指令；修复继续留在本分支。

## 本轮实现

- 把 Mac `PlaybackCoordinator` / `PlaybackClock` 下沉至 LingoCore，Mac 留下文件授权与内容解析适配。iOS 使用同一个 AVPlayer 协调器、200ms 时钟、5 秒/暂停/切页/生命周期保存、真实墙钟学习秒数、进度恢复、句时间轴、音高保持和笔记 CRUD。seek/暂停/缓冲不计学习时间，数据库口径未变。
- iOS 视频 16:9、自定义播放/暂停、进度条、±15 秒、0.5–1.5x、独立英文/中文字幕、自动跟随/手动停跟随与回到当前句；设置使用同一偏好。视频全屏请求 landscape，控制可显隐，字幕与控制在安全区内；回竖屏复用原 AVPlayer。音频页使用真实封面/元数据与同一控制/逐句字幕/笔记。
- AppModel 持有播放器，路由保留 media ID；视频离开 Learn 或进入后台暂停并保存，音频切 Tab/后台仍保留播放。未产生播放记录前不制造继续学习或统计；Learn 保留当前明确打开的内容，否则使用真实最近记录，无历史落到资料库。
- 点词直接出底部 Sheet，没有鼠标悬停接口。词形还原、最长短语、ECDICT、规范化 lemma + 精确原句缓存键、幂等生词和完整来源字段复用核心。`PlayerLookupSession` 直接接 `LookupPlaybackSession`：开前在播/暂停、手动播放优先、关闭只恢复一次、换媒体/切页不恢复。Mac 也使用抽出的 `LookupServices` AI/保存入口，未改 Mac 自动请求 AI 和悬停行为。
- iOS AI 是显式“AI 语境解释”按钮；缓存命中先于凭据读取及网络，固定 `deepseek-flash`、Chat Completions、thinking disabled、拒绝重定向。无 Key/网络错误仍保留本机词典与保存。发音用系统 en-US TTS。Sheet 中来源双语句、cue ID、句起止时间与媒体 ID 原样保存。
- `AVAudioSession` 使用 playback 类别；`UIBackgroundModes=audio`，无需付费 capability。Now Playing 包含标题、真实时长/位置、速度与本地封面；远程播放/暂停/切换及±15秒接共享协调器，远程状态改变计入手动版本。系统中断仅在 shouldResume 且媒体/手动意图未变时恢复，旧音频设备断开即暂停；音频服务重置提供重试路径。物理系统事件与实际后台效果仍待真机。
- 笔记按真实 media ID 列表、时间码跳转、添加/编辑/确认删除；编辑保留原时间与 UUID，数据层未复制。

## 媒体缓存实现与边界

`MediaCache` / `ProgressiveMediaResource` 位于 LingoCore。iOS `ContentRepository.playbackMedia` 只做已存在的仓储到共享播放资源的解析。

- 文件键为**来源隔离后的 media ID 的 SHA256**，没有 presigned URL。版本签名由对象 key、索引 size_bytes 与 index.updated_at 组成；索引版本变化后下一次打开使旧媒体缓存失效。签名 URL 和密钥只在内存中。
- `AVAssetResourceLoader` 供给本地已有字节与 HTTP Range；顺序 GET 同时写连续本地前缀。随机 seek 使用单独 Range，不创建稀疏“假完整”文件，也不等待前缀下载到 seek 位置。关闭/换媒体会停止该资源的请求。
- 部分文件重开 GET 携带 Range / If-Range；206 校验起点与 ETag，200 表示 Range 被忽略时从头重建。响应确认前不把旧部分字节交给播放器。403 后只重新签名重试一次；拒绝重定向。媒体响应为通用application/octet-stream时按真实文件扩展名识别AV格式。
- **完整文件命中**要求实际字节数严格等于响应总长度，并直接用本地 URL；此播放解析路径不读 Keychain、不请求媒体/字幕网络。字幕未缓存时诚实提示，仍不为完整媒体命中发起网络。App 的资料库自动刷新属于独立索引请求，不把它说成“整个 App 启动零网络”。
- 位置：iOS `Caches/LingoholismMedia`。默认 2 GiB（2,147,483,648 bytes）；设置可选 512 MiB / 1 / 2 / 4 GiB，持久化非秘密设置。容量指媒体 payload 的逻辑文件字节，元数据 JSON 不计；设置同时显示格式化占用和精确 bytes。
- 按 lastPlayed LRU 淘汰；活动资源有租约保护，旧租约不能解除新会话的保护。调低到低于活动文件占用时先保留当前活动文件，退出该媒体后继续淘汰；大于上限的单个媒体继续流播，只保留容量内的部分缓存，不能标记可完整离线。
- 清除会失效所有旧写入租约，异步请求不能重建已清文件；当前流播可继续用网络，之后重开再缓存。清除时本地播放的实际持续/跳播行为须真机验收。
- 索引、字幕、封面在 `Application Support/Lingoholism/ContentCache`，与媒体独立计量、不参与媒体淘汰。iOS Caches 可被系统回收；回收后重开按部分/未缓存路径处理。
- 本轮没有桶写请求、没有显式下载页。R2 主库仍只有 GET；sync/ 读写属于 I4，尚未开发。R2 条目不提供难度/分类编辑，未编造索引字段。

## 视觉与工程边界

iPhone、iOS 17+、浅色；没有 iPad 专门布局。视图中没有硬编码色值，沿用 I1 的 Mac 语义 palette / 可替换 Environment 主题；几何使用 iOS token，点词/控制热区至少 44pt，Sheet 圆角 26pt。

设计包 6 张图仍只是视觉参考。无 Sheet 的播放器、全屏、缓冲/错误、Notes/编辑、Settings 等 `Spec-only / Needs visual` 状态按 Handoff 行为与 token 实现，**未宣称像素级视觉验收**。未把概念图、测试音频或示例内容加入产品资源。

免费个人团队配置保留 Automatic，未指定 Team、未添加付费能力、未读取账号/证书密码。Mac 固定签名不变。未触碰 `/Applications`、旧 App、R2-Tools 或实际用户数据库。

## 自动化与构建结果

| 验证 | 结果 | 证据 |
|---|---|---|
| macOS 全量 swift test | **88 项，0 失败**；I1 的65全部保留（含原51），本轮新增23 | `build/QA/I2/mac-tests-final.log` |
| Mac Debug / Release | 固定 R2-Tools Dev clean build，通过 strict/deep 与指纹校验；正式入口最终为 Release | `mac-debug-final.log` / `mac-release-final.log`；`build/signing-info.txt` |
| iPhone 17 Pro / iOS 26.5 hosted XCTest | **48 项，0 失败**；只运行 LingoholismiOSTests | `ios-tests-delivery.log`；`iPhone17Pro-Delivery.xcresult`；`ios-test-summary.json` |
| 实际 iOS Simulator App 构建与测试宿主运行 | 成功，arm64、正常模拟器签名，词典/图标打包 | 同上 |
| iPhoneOS arm64 完整构建 | 成功，**CODE_SIGNING_ALLOWED=NO，仅构建自检，不是可安装真机包** | `ios-device-final.log`；`build/QA/I2/iOSDevice/` |
| 颜色/资源/构建卫生 | 视图无硬编码颜色，iOS 构建分目录；Mac 固定入口一份；ECDICT 同源只读 | `artifact-audit.txt`；git diff --check |

新增23项包括：稳定缓存键/来源隔离、完整与部分判断、磁盘重开、Range与200重置、非连续字节不冒充完整、LRU/活动保护/新旧租约、容量与偏好持久化、清除/在途写入、超大媒体、ETag、完整命中零Keychain、真实URLSession协议夹具403重签、AVFoundation通过实际资源加载器读取真实PCM可播放格式与时长（包含application/octet-stream按扩展名识别）、Sheet两路/手动命令/切页/换媒体、完整来源幂等保存、AI缓存零Keychain/网络与旧结果隔离、共享笔记/进度、系统中断恢复策略。

HTTP/音频夹具仅由测试临时生成，不打入 App。上述 AVFoundation 测试验证可播放格式/时长和资源加载，不等于人工听辨、真实 R2 音画同步、锁屏或后台验收。iOS 48 与 Mac 88 有共享用例，不将其相加冒充独立测试数。原有 UI tests 保留但本轮未运行，GUI 点验由 Muse。

环境记录：首轮 iPhone17Pro 44 项通过；增加末轮保护测试后第一次复验在启动前被 SpringBoard `Busy / Application failed preflight checks` 拒绝，无测试断言运行。只再试一次，`-parallel-testing-enabled NO` 后48项全绿。没有重置模拟器、下载 runtime 或定时轮询；17e 未作为本轮依据。Mac 测试仍有既有 contacts/CoreData 4097 系统服务日志，断言全绿；未访问通讯录数据。构建的 AppIntents metadata skipped 提示不影响构建。

## Muse GUI 点验清单（本轮未执行）

- [ ] iPhone 17 Pro 主模拟器：窄/长标题、加载/缓冲/失败/无字幕、音频/视频真实封面；页面不出现示例数据。
- [ ] 逐一点击所有控制的图标、文字、空白/边缘，均≥44pt；大字体、VoiceOver、可滚动 Sheet 与英文长词不越界。
- [ ] 时间轴/±15秒/0.5–1.5x；独立双字幕四态与 Settings 双向一致；逐句同步/点时间码和空白跳播、点词只查词；手滚停跟随/回到当前句。
- [ ] 查词加载、词形/短语、中文/英文释义、音标/TTS、无词条/无Key/断网、保存幂等与来源句；AI按需与相同原句缓存。
- [ ] 开前播放与开前暂停各测关闭；手动播放/暂停（含锁屏命令）优先；换词无播放脉冲；切Tab/设置/换媒体关闭不恢复。
- [ ] 横屏全屏进入/退出/旋转、安全区、控制显隐、字幕/点词Sheet；回竖屏布局/位置不丢；退后台返回。
- [ ] 音频切Tab/笔记持续，视频离开保存；Notes空态/添加/编辑/时间码/删除确认；导航后的真实统计与历史。
- [ ] Settings容量档位/精确占用、清除确认；索引/字幕/封面不受清除与淘汰影响。

## 用户真机硬门槛（I2 提交收尾/合并前必须通过）

设备：iPhone 13 测试机或用户 iPhone 17 Pro。iOS 17 最低系统须另有**实际运行 iOS 17 的设备**；新版 iPhone 上的新版系统不替代最低版本验收。

免费安装步骤：打开根目录 `Lingoholism.xcodeproj` → scheme **LingoholismiOS** → 仅 iOS target Signing & Capabilities 保持 Automatically manage signing、选自己的 **Personal Team** → 连接/解锁/信任 iPhone，按系统要求启用 Developer Mode → destination 选该真机 Run。若 bundle ID 被占用，仅为 iOS target 选唯一标识；不改 Mac 固定签名。首次需要时在设备“设置 → 通用 → VPN 与设备管理”信任个人开发者。无需付费账号或向任何人提供密码/证书。

### I1 延后四项及数据基础

- [ ] 免费签名安装链首次跑通，并记录机型、系统、Xcode版本与安装结果。
- [ ] 真实断网、强退、重开：能读缓存索引/封面/字幕，显示“缓存索引 · 数据可能过期”；恢复网络刷新正常。
- [ ] 用户在 iOS Settings 重新录入独立 R2 / DeepSeek 凭据；重开保留，不迁移 Mac Keychain。
- [ ] DeepSeek **真实联网**模型测试与真实字幕语境请求；相同 lemma+精确原句再次解释命中缓存，改变原句后重新请求。证据不得包含 Key 或签名URL。
- [ ] iOS **17** 最低系统真机实际安装/启动/核心流程；iOS26.5模拟器不能替代。
- [ ] 本地 Files 导入真实视频/播客与同名 .en/.zh.srt，普通 .srt不冒充双字幕；源文件不动，App复制可播放，删除只影响App内副本。

### I2 播放、查词与系统音频

- [ ] 真实 R2 视频/音频流播、字幕同步、±15s、seek、0.5–1.5x保调；封面/无字幕状态真实。
- [ ] R2 视频正在播放→点词出Sheet暂停→关闭恢复；开前暂停→点词/关闭保持暂停，两路各记录。
- [ ] 查词期间用户手动改变播放状态，以手动为准；设置关闭查词暂停不干预；切Tab/换媒体关闭不恢复。
- [ ] ECDICT词形/最长短语、TTS、AI、重复加入只一条；原句双语、media/cue和起止时间正确。
- [ ] 杀进程重开，Learn能恢复原媒体ID与最近保存位置（周期5秒，暂停/切页/失活额外保存）；切Tab/退后台返回不丢进度。
- [ ] 播客后台连续播放与锁屏持续；锁屏/控制中心显示真实标题/封面/时长/位置，播放/暂停/前后15s均有效。
- [ ] 来电/系统打断：符合shouldResume且用户未改意图才恢复；打断期间手动暂停不能被覆盖；耳机拔出暂停；重新播放可恢复。
- [ ] 视频全屏横屏、安全区、控制显隐、英文点词/中文字幕、Sheet关闭/返回竖屏与前后台，均无错位与跳进度。
- [ ] 笔记真实添加/编辑/跳播/删除，重开保留；真实学习秒数不计暂停/seek/缓冲，倍速仍按墙钟，与Mac口径一致。

### 缓存真机细节（单列记录，不能以测试夹具代替）

| 验收记录 | 待填写 |
|---|---|
| 机型 / iOS / 日期 / 网络 | |
| 视频标题 / media ID（不含签名URL） | |
| 音频标题 / media ID | |
| 真实媒体 payload 大小（bytes） | |
| 选择容量上限（bytes） / 初始占用 | |
| 首次流播时占用增长、随机seek未阻塞 | |
| 中途停止后的缓存字节 / 再开续存结果 | |
| 完整标志与实际媒体文件长度 | |
| 飞行模式强退重开已完整缓存R2视频，播放/seek/字幕/点词结果 | |
| 完整命中无媒体网络/Keychain读取的调试证据 | |
| Settings精确bytes与媒体目录文件大小之和 | |
| 至少多部媒体触发上限，淘汰对象与lastPlayed顺序、当前播放保护 | |
| 改小容量/单部超过上限时持续播放、不假称完整离线 | |
| 清除后归零、异步不重建旧缓存、当前音频/视频行为 | |
| 索引/字幕/封面清除前后保持、离线列表过期提示 | |

- [ ] Mac用户最终回归仍正常；自动化88项与构建通过不等于Mac GUI/真实服务复验。

## 尚未验证 / 合并状态

本轮验证止于自动化与构建。**没有 GUI 截图、GUI 点验、真机安装、人工听辨、真实 R2 媒体缓存/大文件淘汰/清除、物理飞行模式、真实 DeepSeek请求、锁屏/来电/拔耳机、iOS17实机验收**。所有上方勾选项当前均未通过。网络夹具不能替代真实服务，iPhoneOS未签名构建不能替代免费签名安装。

这些是 I2 收尾前置条件，当前不提交、不合并。I3 四档 SRS UI、I4 R2 sync/ 不在本轮开发范围；核心原SRS/双库/UUID与时间戳保持。

## 2026-10-18 · I2 修复轮 1：真实 R2 流播 pump 栈溢出

范围仅本问题；仍在 `codex/i2-player`，基线提交仍为 `7d0f544`。本轮不提交、不推送、不合并、不建 PR，没有 GUI 点验。

### 根因与修法

Muse 在 iPhone 17 Pro / 真实 R2 S01E01 点播放后观察到 SIGBUS，报告的 media-stream 栈是 `pump` 数百层递归直至 `MediaCache.read/size/attributesOfItem`。此处是**同步递归造成栈溢出**，没有按内存不足或权限问题处理。

旧实现把 AVFoundation 的 `currentOffset` 当作 `respond(with:)` 后立即可见的同步确认，响应后未经“游标确实前进”检查便重新递归；并且读取时用 `max(requestedOffset,currentOffset)`，递归判据又直接读取 `currentOffset`。偏移发布滞后/部分供给/边界条件下可以重复读取、响应同一缓存区间，调用栈没有常数上界。旧的短 Range 完成路径还会把有效的部分响应当作连接失败，缺少明确的缺口续供状态。

- 每个请求持有独立 Loading 状态：明确游标、元数据是否已提交、当前 URLSession task、是否已安排续延。响应前先推进自有游标；AVFoundation `currentOffset` 仅用于初始定位。
- `pump` 不再同步自调用。每轮最多读 **8 × 256 KiB = 2 MiB**，确实推进且仍有缓存字节时才排一次串行队列续延；调用深度恒定。缺口只发一个 Range 或等待已有网络事件；远处 seek 立即单独请求 Range。
- 终止条件：游标到达请求/资源终点即 finish；空回调不推进、不排队重试，等待后续真实数据或完成事件；0字节网络EOF/无进展EOF报错；缓存声明区间却读到EOF立即报错；取消/换媒体移除请求并直接取消其 task，迟到回调/续延不复活；206确实推进才从新游标续供，200忽略Range时重建缓存前缀。
- MediaCache 初始化/打开时核对真实文件大小，之后维护落盘长度与总占用账本；`read/received/usage/write` 热路径不调用 `attributesOfItem`。复用独立读/写 FileHandle，重建/清除/移除/会话结束关闭；未超限不排序淘汰。请求身份查找改为字典、取消直接使用 task，元数据仅向同一请求填一次，并避免完整分片的额外 subdata 拷贝。
- 播放协调、进度/学习时间、字幕、查词、密钥与主题均未另改。

### 红 → 绿证据

先只加流播测试、保留旧实现运行，`red-fragments.log` 中 **1项失败，8秒异步超时，退出码1**。本次自动化没有重现 SIGBUS，不能把超时说成已经捕获与 Muse 相同的崩溃。

最终夹具也在隔离的修复前源码上复核（`build/QA/I2/Fix1/RedHarness`，核心两文件来自本轮修改前快照，不替换工作分支源码）：`red-final-fixture.log` **1项失败，8秒超时，退出码1**。该夹具遵守请求 Range 的终点，同时把可返回区间截短；每批先送空边界再送小分片，异步续供，40秒PCM实际 seek 到30秒后要求继续推进。

同一测试、同一断言在修复后通过。最终 Mac 回归中为 **11个HTTP请求、290个分片回调批次**（每批先空后非空），断言上限仍为 `<128` 请求 / `<4096` 批次；没有放宽原断言、删测试或用伪播放状态代替推进。

本轮新增 **7项**：

1. 小分片 + 短206 + 空边界，实际AVPlayer跳播并继续推进，HTTP/回调计数有界。
2. 0字节网络EOF有界失败，不继续空转请求。
3. 请求已在途后取消/换媒体，迟到分片不再推进。
4. 缓存文件实际被截断，读取EOF有界结束。
5. 完整缓存区间加载成功，不重复发HTTP Range。
6. 分片200忽略Range，旧前缀/旧长度被重建，按新长度完成且请求有界。
7. 落盘长度热路径使用账本，读取EOF返回空；下次打开才重新核对大小。

### 最终验证与覆盖安装

- **Mac swift test：95项，0失败**（原88完整保留 + 新增7）。`build/QA/I2/Fix1/mac-tests-final.log`。
- **iPhone17Pro / iOS26.5 hosted测试：55项，0失败**（原48 + 新增7），没有运行GUI tests。`ios-tests-final.log`、`iPhone17Pro-Final.xcresult`、`ios-test-summary.json`，均在 `build/QA/I2/Fix1/`。
- **Mac Release** `Tools/build_app.sh Release` 固定 R2-Tools Dev 构建、strict/deep和证书指纹通过；正式入口仍唯一 `build/Lingoholism.app`。`mac-release-final.log` / `build/signing-info.txt`。
- **iOS模拟器 App**：同一17 Pro destination clean build，确认产物不含 XCTest 插件、验签后 `simctl install` **覆盖安装**。没有 uninstall、erase、删App数据、重置设备或下载runtime。`ios-app-build.log` / `ios-install.log`。
- 安装后数据容器UUID变更，不能声称路径相同；SQLite仍存在，播放进度记录数量仍为1条，local_media/vocabulary/notes/ai_cache计数均未变，非空R2配置仍在。仅核对记录数量与配置存在性，**未读取或输出真实凭据**；Keychain未清除、未迁移；真实凭据可用性留给Muse，不以配置存在性冒充密钥验证。证据为 `installed-data-before.json` / `installed-data-after.json`。
- hosted测试会将测试插件注入构建产物，因此最后重新 clean build 并覆盖普通App；不把测试宿主包当作Muse交付入口。
- `git diff --check` 通过。Mac既有contacts/CoreData4097及AppIntents metadata skipped日志仍只作已知系统提示，测试与构建断言通过；本轮没有环境失败或重试。

### 留给 Muse 的复验 / 尚未验证

安装完成后停下，**没有启动或点击GUI进行点验**。请Muse在同一iPhone17Pro模拟器、原有真实凭据与数据上，重新打开S01E01，测试播放持续推进、seek/±15s、暂停/继续、字幕同步/点词Sheet暂停恢复、换媒体/返回和缓存续存，确认不再闪退，并提供实际运行结果。

该真实R2 GUI复验、真机后台/锁屏/系统中断及既定真机硬门槛仍未通过；自动化的PCM/URLProtocol不替代真实S01E01点验。本轮没有重跑iPhoneOS构建或真机安装，也没有将此前未签名设备构建更新冒充本轮真机证据。I2保持未提交/未合并。

## 2026-10-18 · I2 修复轮2：音频进度、清缓存偏好、速率显示

仍为 `codex/i2-player` / HEAD `7d0f544`。未提交、推送、合并、建PR或GUI点验。本节更新历史验证状态，不把Muse结果写作GPT自测。

用户提供的Muse复验：修复轮1后，同一17 Pro模拟器、真实凭据和R2内容的视频/音频流播、点词Sheet两路暂停恢复、真实AI与同句缓存、±15s、实际倍速、双字幕、笔记CRUD、媒体缓存280.4MB清除归零、全屏进出通过。本轮只处理三项遗留问题。

### 1. 音频scrub后时间/滑块冻结

原控制视图持有 `scrubbing/target`，仅在native Slider的 `onEditingChanged(false)` 清除锁存；缺失结束回调时显示永久使用target，核心clock、字幕与统计仍继续。修复删除显示锁存，新增共享 `PlaybackControlState` 直接订阅核心clock；Slider每次绑定写入调用现有coordinator.seek，结束回调仅额外flush，不再决定是否恢复显示。未新建播放器或计时器，不靠重进页面恢复。

红灯先将原scrubbing/target语义原样抽入可观测状态（`PlaybackControlState-red.swift`），运行真实PCM音频会话：开始拖动、绑定写入6.3秒、不发送结束回调。同一测试3秒超时，显示6.3、核心2.8005秒，4条断言失败；正常发送结束回调用例通过。修复后同一断言要求同一AVPlayer/同一媒体会话中连续两次发布>6.5秒且与真实clock相符，转绿。另覆盖正常scrub结束后继续seek推进。

边界：这是旧锁存语义的自动化红→绿，**没有用GUI捕获UIKit为何只在音频布局丢失结束事件**，不冒充Muse原操作的原生事件录制。修后实时seek的拖动体验/远程媒体连续seek仍由Muse复验。

### 2. 清缓存后英文字幕偏好关闭

媒体缓存与用户SQLite为独立路径；清除只停止缓存写入、删除MediaCache文件并刷新占用。直接清除用例在旧代码即通过，**没有发现清除函数删除偏好或重写默认值**。

可证明的问题是偏好持久化依赖SettingsView后续onChange：模型Toggle绑定已变true但视图回调未发生时，SQLite仍是旧false，重建模型会读回false。新增真实IOSAppModel测试先保存false，再执行相同Toggle绑定setter设true，不靠视图回调；旧实现落盘值、清除后落盘值、重开模型三处失败（1项/3条断言），修后转绿。

五项播放偏好改为在IOSAppModel属性实际改变时立即保存，初始化读盘不反写；移除重复onChange/手动保存，Settings与播放器共用同一绑定，CC菜单使用明确值Toggle、设置控件附稳定身份。没有强行把英文恢复true或绕过保存的false。真实模型回归覆盖全开、混合开关、速度、容量、清除归零、离页和重开，逐项验证原值不变。

**仍未确认的部分**：用户补充清除后未开CC popup、未点英文chip（发现关闭后的恢复操作除外），因此不按误触、CC操作或延迟点击归因。上述落盘缺口已复现并修复，但它**尚不足以证明Muse在同一App内“清除后英文值变false”的确切触发链**。该GUI缺陷不能仅凭当前绿灯宣称验收通过。

为复验保留小范围OSLog：subsystem `com.slade2.lingoholism.ios.v1`，category `PlaybackPreferences`。只记录模型身份、ready/clear.begin/clear.end四个开关和已存英文值，以及五个固定播放偏好的old/new与调用栈；不记录密钥、Endpoint、签名URL、原句或媒体内容，不读真实Keychain。若再现，可只读回取日志，区分模型重建与偏好setter写入：

```sh
xcrun simctl spawn 9CF40240-90B0-47FF-8A9A-AF778E8DB823 log show --last 10m --style compact --predicate 'subsystem == "com.slade2.lingoholism.ios.v1" AND category == "PlaybackPreferences"'
```

### 3. 速率按钮文案/无障碍不更新

实际rate已改变，问题在原native Menu标签刷新路径。速率标签统一观察 `PlaybackControlState.rateText`，独立Menu视图直接订阅该状态，改变速率时更新Menu身份；文案与无障碍名称共用同一值。状态测试验证1x→1.5x→1x的连续发布和“播放速度 1.5x / 播放速度 1x”，不靠实际rate变化替代文案断言。native Menu渲染/VoiceOver朗读仍由Muse确认。

### 证据与最终计数

证据目录 `build/QA/I2/Fix2/`：

| 验证 | 结果 / 证据 |
|---|---|
| 旧scrub状态 | `red-control-state.log`：3项中1项失败，3秒超时/4条断言；旧状态及原PlayerView快照均保留 |
| 旧偏好落盘策略 | `red-preference-lifetime.log` / `Preference-Red.xcresult`：1项失败/3条断言；旧策略快照 `IOSAppModel-preference-red.swift` |
| 修后定向 | `green-control-state.log`、`green-preference-control.log`；最终新增用例均纳入全量 |
| Mac swift test | **99/99，0失败**，原95全部保留+4；`mac-tests-final.log` |
| iPhone17Pro / iOS26.5 hosted XCTest | **62/62，0失败/0跳过**，原55全部保留+共享4+iOS模型3；`ios-tests-delivery.log` / `iPhone17Pro-Delivery.xcresult` / `ios-test-summary.json`；未运行GUI tests |
| Mac Release固定签名 | `Tools/build_app.sh Release`成功；`mac-release-final.log`及 `build/signing-info.txt`；strict/deep和固定身份验证通过，正式入口仅 `build/Lingoholism.app` |
| 普通iOS App | 测试后同destination **clean build**成功，`ios-app-build.log`；验签/无XCTest插件后 `simctl install` 覆盖同一17Pro UDID，`ios-install.log`；未卸载/重置/删数据/下载runtime |
| 安装完整性 | `artifact-audit.json`：安装二进制与构建SHA256相同，紧邻安装前后9张用户表行数与内容摘要完全一致；未读取/清除/迁移Keychain。容器UUID改变，不宣称路径相同 |

审计边界：最早测试前 `installed-data-before.json` 与测试后相比9表数量全同，但settings/playback_progress/playback_daily摘要变化；旧容器不可用，未查明逐列变化，不能声称从测试前起全部字段相同。另存紧邻普通App覆盖安装前 `installed-data-pre-overlay.json`，与 `installed-data-after.json` 九表摘要相同，明确证明**最后覆盖安装本身**保留数据。未输出用户内容或真实凭据；凭据实效待Muse。

夹具首次缺try编译错误已修正；预期红灯为断言失败。Mac原Fix1取消路径偶现AVFoundation“request already finished; ignoring”，断言通过，本轮未扩展第四项修复或屏蔽提示；原contacts/CoreData4097系统提示保留。无构建/测试运行环境失败或环境重试。首次数据审计相等假设失败，保留实际差异并改用紧邻安装快照，不抹去早期证据。

### Muse待复验与残余未验

- [ ] 同一BBC Hot Weather音频会话，播放中scrub约63%，持续数分钟，时间/滑块跟随真实位置，暂停/继续、±15s、切Tab返回正常；视频亦回归。
- [ ] 四项字幕/播放开关全开，确认保存，清缓存、离页、再进设置/播放器，偏好保持；另测混合开关。若英文再关闭，记录时刻并回取上述日志，不归因于未发生的CC/chip点击。
- [ ] 音频/视频速率1x→1.5x→1x：按钮文案、无障碍标签与实际速率同步。
- [ ] 原真实R2凭据仍可用，播放/点词/AI/笔记/全屏/缓存清除无新回归；本轮GPT未启动GUI验证。

本轮没有真机运行、个人签名安装、iOS17最低实机、锁屏/控制中心/物理中断、真实断网复验或新iPhoneOS构建，原真机硬门槛全部保留。停下等待Muse/用户验收，**不提交、不推送、不合并、不建PR**。

## 2026-10-18 · I2 修复轮3

用户提供验收背景：2026-10-18已在用户iPhone17Pro真机通过Personal Team签名Run安装启动、独立凭据录入、流播、缓存、锁屏/中断等功能面；这是用户结果，本轮GPT没有做真机或GUI点验。iOS17最低版本验收不能由该新版设备替代。仍codex/i2-player，基线7d0f544，禁止提交/推送/合并/PR。

| 项目 | 代码层原因与改动 |
|---|---|
| F3-1 | Home同一LazyVStack内多组ForEach重复出现同一媒体ID（继续学习/本周常学/我的内容），又将多种高度的标题与卡片作为lazy直接子项；资料库没有跨分区重复。移除首页惰性布局，用普通VStack完整测量/呈现现有条目，避免跨分区复用与滚动高度估算。属于依据代码的布局原因分析，未以GUI录屏证明消除真机重影，待Muse复验。 |
| F3-2/3 | 原系统largeTitle与trailing toolbar按系统分两行；Home改显式HStack标题/gearshape设置按钮，44pt热区；独立搜索行紧随标题，副标题与分区原序保留，设置页恢复可见导航栏。其它Tab设置入口也改齿轮。 |
| F3-4 | 原视频ZStack无论fullscreen均画字幕胶囊；竖屏移除画面内字幕，新增画面外当前句带，CC仅控制该带；全屏复用紧凑字幕带贴底（控制显隐不影响字幕）。音频没有原大字当前句组件。 |
| F3-5 | 原每个英文词minWidth44且额外水平padding，空格token被过滤，导致单词排版宽度被人为放大。文字改subheadline固有宽度，空格/标点完整保留；44pt点击overlay不占排版宽度，行高保持44pt点击标准、句卡内边距收紧。相邻短词点击overlay会重叠，精确点词与换行须Muse验证。 |
| F3-6 | 复用共享coordinator.sentence：iOS视频/音频和Mac主行只留上一句/播放/下一句，删除Mac±15s按钮。无字幕两端均禁用句按钮，优先英文轴、无英文时用中文轴，seek同步刷新cueIndex以支持暂停态。句边界钳制，既有seek保留播放意图。锁屏使用独立skipForward/Backward的±15s命令，未与主行共享动作，按本轮范围保留；Mac Shift方向键亦保留。 |
| F3-7 | 原CC/chip/设置共用english/chinese，现playerEnglish/Chinese仅CC和当前句/全屏；原english/chinese仍管列表和设置。player.subtitle.en/zh键首次缺失时从旧值落盘，之后独立，模型didSet即时保存；UserStore白名单显式加入新键。保留PlaybackPreferences日志并扩展新键。 |

新增测试：共享2项验证无字幕/首尾/中文轴/暂停cue显示及播放意图；iOS模型1项验证旧false/true迁移、两组独立即时落盘、清除与重新打开不重置。原Mac99/iOS62全部保留。原轮1流播、轮2scrub/速率/偏好断言继续全量运行。

过程错误：第一次漏加新键白名单使iOS偏好初始化中断、17条断言失败；白名单已补，未削弱断言。Mac按钮替换误及快捷键语句导致编译失败，修正后重跑。首轮hosted宿主仍按旧入口打开安装库，新键因白名单拒绝未写入；之后将测试宿主启动模型隔离到临时目录，测试用例同样使用隔离目录，不手动修改真实数据库。

本轮GUI复验清单（Muse/用户执行，不以自动化代替）：

- [ ] Home完整显示3条R2，往返快速/慢速滚动各分区无迟显/闪烁/重影，标题与齿轮同行、搜索在下方，点击设置/返回正常。
- [ ] 视频竖屏画面无字幕覆盖，独立字幕区紧凑；全屏底部字幕/控制安全区与显隐正常，音频和视频字幕列表正常空格、换行、中文协调；相邻短词/长词点词准确。
- [ ] iOS视频/音频、Mac主行上一句/下一句首尾/无字幕/暂停/播放行为一致，暂停立即显示目标句；锁屏独立±15s维持既有行为。
- [ ] 首次升级沿旧英/中偏好初始化两组；关CC英文列表不变、关chip英文当前句不变，设置仅影响列表；强退重开与清缓存后两组仍独立保留。
- [ ] 轮1无崩溃、轮2音频scrub和速率标签/无障碍实时刷新、两组偏好即时落盘、点词暂停恢复、AI和笔记不回退。

本轮未做GUI、真机或真实网络请求，首次升级UI与短词点击overlay重叠需重点复验；没有新iPhoneOS签名/安装证据。仍未通过的最低iOS17实机等原门槛保持，用户本轮提供的iPhone17Pro验收背景不替代它。

### 修复轮3最终自动化/构建交付证据

证据统一在 `build/QA/I2/Fix3/`：

- **Mac 101项、0失败**：原99+共享新增2，`mac-tests-complete.log`。当前SwiftPM分别运行MacLookupTests **14** 与LingoCoreTests **87**，需相加，不能只取日志最后的87；旧测试全部保留。
- **iPhone17Pro/iOS26.5 hosted XCTest 65项、0失败/0跳过**：原62+共享2+模型1，`ios-tests-complete.log`、`Complete.xcresult`、`ios-test-summary.json`；无GUI tests。
- **Mac Release固定签名通过**：`mac-release-delivery.log`、`build/signing-info.txt`。固定证书SHA-1 `0EEE41C8B2328176C2A3AE2A1E805F97BD274857`，strict/deep通过，正式App仅 `build/Lingoholism.app`。首次脚本因该项目App运行而保护性停止，用户回复“已退出”后成功；未触碰/Applications旧App。随后因补齐首句之前的下一句边界，最终源码重新构建成功。
- **iOS普通App clean build成功**：`ios-app-build.log`，确认无XCTest插件并验签。首次数据审计发现设备已Shutdown；仅CLI正常boot同一UDID一次后重做成功，无重置/擦除/卸载/下载runtime/GUI启动或操作，无轮询重试。`ios-install.log`记录覆盖安装。
- **数据保留审计通过**：`installed-data-before.json`、`installed-data-after.json`、`artifact-audit.json`、`audit-install.log`。紧邻覆盖安装前后九表数量与内容摘要一致；容器UUID变化正常，安装二进制与构建SHA256一致。未读/清/迁移Keychain，实际凭据继续由Muse验证。仅只读汇总真实库，测试用临时隔离库；没有手工修改用户数据库。
- 首次含断言失败的iOS运行在测试结束后持续输出Package Graph，已停止该失效运行；最终同源码正常全量通过，保留原失败日志，不冒充红→绿GUI复现。Mac原有系统提示不屏蔽。`git diff --check`通过。

自动化和构建交付完成；仍 `codex/i2-player` / HEAD `7d0f544`，没有提交、推送、合并或PR。视觉稳定性、查词热区精度与上述GUI/真机清单未由GPT验证，等待Muse与用户验收。

## 2026-10-18 · 修复轮3 GUI复验（Codex执行）

用户本轮明确改变分工，授权Codex实际驱动模拟器。设备仍为iPhone17Pro / iOS26.5，UDID `9CF40240-90B0-47FF-8A9A-AF778E8DB823`。使用XCUITest合成真实点击/拖动/滚动并读取AX、simctl截图/录屏；没有用模型状态单测或源码推断代替GUI结果。没有真机点验。本节证据根目录统一为 **`build/QA/I2/Fix3/verify/`**，以下文件名均相对该目录。

### 基线差异（开始时已报告）

只读核对为：视频911224 / 1368535ms，即15:11 / 22:48、约66.6%，**不是用户提示的约76%**；词汇本1词、媒体缓存273569541 bytes符合。播放器组英/中false/false、底部组true/true。见 `baseline.json`、`baseline-screen.png`。没有为凑基线改数据库、回写76%或清缓存。复验过程中经正常UI操作改变播放位置、字幕偏好和缓存占用，属于本次明确授权的操作，不将最终数据说成与复验前完全相同。

### 逐项结论

| 条目 | 结论 | 实际操作与证据 |
|---|---|---|
| **V1 / F3-1** | **PASS（本次模拟器路径）** | 慢速上下各完整一遍，快速上下往返3遍，底部3条均完整出现；未见原报告的空白迟显、条目消失或内容叠印。`V1-home-bottom.png`、`V1-home-bottom-slow.png`、`V1-fast-top/bottom-1/2/3.png`；原始 `V1-scroll.mp4`，另以ffmpeg抽2fps连续取样检查 `V1-contact-01/02/03.jpg`。不是逐帧形式证明，也不替代真机复验；本轮未回装旧版，不能把当前不闪说成已实验隔离旧根因。 |
| **V2 / F3-2/3** | **PASS** | 实际首页标题与齿轮同行、搜索在下，进入设置并返回；Library/Learn/Vocabulary/Review均截图见齿轮。`V2-home-top.png`、`V2-settings.png`、`V2-home-return.png`、`V2-library-gear.png`、`V3-video-portrait-initial.png`、`V2-vocabulary-gear.png`、`V2-review-gear.png`。 |
| **V3 / F3-4** | **PASS（App字幕层）** | 当前句带位于竖屏视频外；结合V6的CC操作确认仅CC控制该带。横屏后紧凑英/中字幕在底部，控制显隐、暂停显示控制栏实际操作成功。以稳定的 **simctl** 截图 `V3-fullscreen-simctl.png`（隐藏控制）和 `V3-fullscreen-controls-simctl.png`（显示控制）为准；便于查看的等比缩小JPEG同名加 `-view`。竖屏 `V3-video-portrait-band.png`、`V6-chips-off-player-on.png`。媒体源自身有烧录字幕，视频画面内原有文字不由App CC控制，未修改R2对象或声称能去除源内字幕。 |
| **V4 / F3-5** | **初始FAIL → 修复后PASS** | 真实点a打开real，见 `V4-FAIL-V4-word-a.png`、`words-probe.log`；顺手修复见下。相同句“That wasn't a real date.”的That/wasn't/a/real/date逐个中心点击后标题分别为that/wasn't/a/real/date，`V4-word-That.png`、`V4-word-wasnt.png`、`V4-word-a.png`、`V4-word-real.png`、`V4-word-date.png`，`words-located.log`记录点击坐标和Sheet AX。长词另测programmes→programme（正常复数还原，非邻词误中），`V4-long-word-final.png`、`audio-boundary.log`；此前Actually→actually也实际点击并有AX记录，但该次失败组合运行的xcresult未完整落盘，不能冒充有可导出的独立截图。词间空格/紧凑排版通过实际截图确认。 |
| **V5 / F3-6** | **PARTIAL PASS** | iOS视频/音频主行均上一句/播放暂停/下一句；两态跳句与首尾边界实际通过。`V5-video-previous-paused.png`、`V5-video-next-paused.png`、`V5-video-next-playing.png`、`V5-video-first.png`、`V5-video-last.png`；音频对应 `V5-audio-*.png`（含first/last）。视频末句22:40，未超过22:48。**Mac GUI未验证**：原生cua接口不存在，选定项目App窗口的screencapture亦失败，已停止，不以Mac单测代替截图，见 `mac-driver-blocked.txt`。现有3条均有字幕，**无字幕按钮禁用未做GUI验证**，未往用户库塞测试媒体凑验收；仅已有核心自动化覆盖此边界。 |
| **V6 / F3-7** | **PASS（现有已迁移数据）** | CC英文关闭、列表仍英文；关闭底部英/中、播放器两语言仍在；设置实际UISwitch拨钮切英文只改变底部组。`V6-CC-English-off-list-on.png`、`V6-chips-off-player-on.png`、`V6-settings-bottom-English-on.png`、`V6-player-after-settings.png`。成功执行simctl terminate/launch后，CC英/中仍Selected、底部英/中仍未选，`simctl-restart.log`、`V6-after-simctl-restart.png`、`V6-after-simctl-restart-CC.png`、`simctl-restart-gui.log`。首次缺键迁移的GUI没有在用户库重新模拟；自动化覆盖，未删键伪装首次升级。 |
| **V7 / 回归抽查** | **PASS（抽查范围）** | 开始视频续播15:11与实际库一致（基线差异已报告）；真实播放点词If→Sheet暂停→关闭恢复暂停键，`V7-video-playing-before-word.png`、`V7-video-lookup-paused.png`、`V7-video-lookup-resumed.png`、`persist-lookup.log`。音频scrub后实际259.829→262.2秒，截图时间/滑块继续推进并显示对应高亮；`V7-audio-after-scrub.png`、`V7-audio-progress-advanced.png`、`audio-final.log`。速率按钮及AX更新1.5x，`V7-audio-rate-1.5x.png`。抽查未观察到非预期App崩溃；脚本主动终止/失败后的测试清理不冒充崩溃，也不据短时抽查保证任意长时间无崩溃。 |

### 允许范围内的顺手修复：V4短词命中

根因由本轮真实操作确认：每个词独立44pt透明overlay互相重叠，a的文字中心(约116.5,708.7pt)落入后绘制real的overlay，点击真实传给real。旧源码保存在 `PlayerView-before-hit-fix.swift`，旧点击/Sheet结果有截图和AX，不能按词形还原解释a→real。

修复仅在iOS呈现层：保留紧凑文字、空格和原token offset；anchorPreference收集可见词框，整句共用至少44pt高的点击区域，统一按实际文字边界的最近距离选词，空白等距时按offset确定性选择。删除相互覆盖的独立词按钮热区；每个词保留带原词标签的无障碍默认动作。查词仍调用同一 `PlayerLookupSession.select`，没有复制词形还原、播放会话、AI或保存逻辑。这个实现提供整句统一点击区域，不再宣称相邻短词拥有互不重叠的44pt宽独立区域。

新增iOS测试 `testWordHitTargetUsesVisualShortWordBoundsAndWrappedLines`：相邻短词中心、空格等距、换行与空集。修后受影响 **iOS66/66全绿**（原65+1），`hit-fix-tests.log` / `HitFixTests.xcresult`。Mac本轮重新swift test **101/101全绿**（14+87），`mac-tests-current.log`。旧流播/音频scrub/速率/偏好断言未删未改。Mac源码未因这次命中修复变化，Release沿用修复轮3最终固定签名构建，重新strict/deep验签通过，`mac-signature-check.log`，不谎称本GUI轮重建了Mac Release。

GUI QA脚本完整副本 `NavigationTests-QA.swift`；临时追加的方法已从产品测试源恢复，保留原文件，不把真实用户R2内容写进产品/常规夹具。成功取证结果包包括HomeProbe、ScrollProbe、WordsLocated、GroupsKnob、SimctlRestart、PersistLookup、FullscreenObserve、FullscreenPausedFixed、AudioFinal、AudioBoundary；不要把所有探索运行整体宣称“GUI测试零失败”。

### 驱动限制与失败记录

- CUA仅有浏览器面，无原生App接口；Mac `cua.getApp`缺失，精确窗口截屏也失败，已按预算停止。项目正式Mac App按授权打开，未打开/改动/删除/替换/Applications内旧App或R2-Tools。
- 探索脚本遇到：未滚到目标句时找不到That；SwiftUI AX类型差异；重启Learn按最近记录打开音频；全屏退回旋转动画中重复控件/旧坐标；Form开关未滚入视口；点击Switch行中心未触及实际拨钮。均据真实界面/AX纠正驱动，不把脚本定位失败说成产品缺陷或PASS，也未因此擅改播放器业务逻辑。一次QA脚本将XCUIElement当Query的编译错误已修。
- XCUITest旋转瞬间截屏出现黑块/裁切；稳定后的独立simctl截图正常，原始瞬时截图保留作过程证据，不能作为最终横屏视觉结论。只有ffmpeg等比缩小/录屏抽帧，没有绘制或重构UI截图。
- 一次失败组合运行GroupsAudio在测试结束后持续Package Graph、结果缺Info.plist，停止该失效进程；其附件导出失败，不再反复重试或伪造缺失截图，所需项目已用独立成功运行重新取证。曾一次simctl terminate发现测试清理已结束App，之后另一次实际运行中的terminate/launch成功，见独立日志。
- 无卸载、erase、模拟器重置、GB级下载、用户数据库手工修改或直接Keychain读取/清除。正常App播放/设置会按授权保存用户状态。

### GUI轮最终普通App交付与状态

- 最终同源码普通iOS App **clean build成功**：`ios-app-build.log`。覆盖同一UDID，未卸载或清数据，安装包无XCTest插件；安装二进制与build产物SHA256一致，`ios-install.log`、`audit-install.log`、`artifact-audit.json`。
- 紧邻这次覆盖安装的 `installed-data-before.json` / `installed-data-after.json`，九张用户表行数及内容摘要完全一致。容器UUID改变；不声称路径相同，也不把“安装保留”说成“整轮GUI没有修改过偏好/进度”。Keychain未直接读取、清除或迁移。
- `state-after-ui.json`记录最终正常落盘状态：CC英/中true/true，底部英/中true/false（V6重开验证时底部是false/false，后来音频点词复验按UI重新开启了底部英文）；词汇本仍1词；视频839807ms、音频265226ms；媒体payload合计280379615 bytes（从初始仅视频缓存增加音频缓存，未清除）。没有把测试后的状态暗中恢复成提示的76%。
- Mac正式App仍只有 `build/Lingoholism.app`，本轮101测试全绿、签名复核通过；GUI驱动失败不代表Mac GUI已验收。没有新真机验收或iOS17最低系统运行证据。
- 最终可驱动部分完成；**V5保留Mac GUI、无字幕媒体GUI两项未验证**。V1的2fps取样有检查粒度限制，原视频供复查；本轮不以模拟器结果覆盖真机终验。
- `git diff --check`通过。仍 `codex/i2-player`，HEAD **7d0f544**，无提交/推送/合并/PR，改动留在工作区。


## I2 修复轮 4（2026-10-21）

本轮仅 F4-1 / F4-2，用户继续授权 Codex 用 XCUITest 实际驱动模拟器。仍为 `codex/i2-player` / HEAD **7d0f544**，未提交、推送、合并或建 PR。证据根目录 **`build/QA/I2/Fix4/`**，以下文件名相对该目录。无新真机结论。

### 改动与根因

- **F4-1 行距**：上一轮去掉了重叠词按钮，但文字 token（含空格）仍有 `minHeight:44`，WordFlow 以最大 token 高度作为每行高度，所以当前句带、视频和音频字幕列表都被撑高。现删除 token 的最小高度，维持 `.subheadline`；WordFlow 行间额外间距 1.5pt，默认实际词框约18pt高、行步长约19.5pt，回到正常正文级行距。整句统一命中区、anchor 词框最近距离选词、原 token offset 与无障碍词动作保留，不恢复重叠热区；本轮明确不以44pt热区撑文字行。
- **F4-1 恒定布局**：旧当前句带只在 active cue 存在时创建，内容行数也直接参与父 VStack 测量；视频只依赖 aspectRatio，受下方可用空间竞争影响。改为视频按页面宽度显式固定16:9，当前句带始终挂载且满宽，字幕间隙与关闭语言保留等高空位。英文预留 **3行**、中文 **2行**，每预留行22pt、组间4pt，默认总高 **114pt**（随 subheadline Dynamic Type 等比缩放）；竖屏及全屏共用。每种语言超长内容可在自己的固定槽内纵向滚动，换句重置内容身份，不扩张视频或整个字幕带。当前本地S01E01字幕832句，英文字符数p95=78、中文p95=25，为这个取值提供数据参考；字符统计不是所有字体/设备上排版覆盖率的证明。`subtitle-lengths.json`。
- **F4-2 显隐**：原来仅全屏有4秒 task，未统一覆盖竖屏、菜单和拖动。新增纯呈现状态 `IOSVideoControlsState`，竖/横屏共用：播放中最后交互后3秒、0.2秒淡出；点击画面切换；暂停保持显示；查词、拖动、速率/CC popover展开时保持显示，结束重新计时。视频尺寸不随显隐变化，竖屏释放的控制区空间由字幕/笔记下部区域吸收，当前句带不随控件消失。视频菜单改为可观察开合的 popover；音频保留原Menu和实时速率文案，不应用自动隐藏。播放/seek/计时/LookupPlaybackSession仍来自共享核心。
- 本轮实际GUI试验发现两处初版接线缺口并修正：空cue虽已固定高度但内容宽度缩到16pt，补满宽；用Slider原生editing结束事件解锁会再次受原生结束事件丢失影响，导致控件永久保持显示，改用可自动复位的 `@GestureState` 管理拖动保护，不改变轮2核心时钟显示路径。旧失败结果/录屏保留，不把初版当最终通过。

### 实际 GUI 复验

| 项目 | 结论及实际证据 |
|---|---|
| S01E01连续播放、包含字幕间隙 | **本段布局抽查通过；逐帧像素严格一致未证实**。原始 `F4-verified-playback.mp4`；约15:02→15:20连续播放，中间15:11附近字幕间隙可见。`VideoVerified.xcresult` / `video-verified.log`，8次实际AX采样视频矩形全部(0,116,402,226)pt、字幕带高度114pt且宽402pt。控件隐藏后字幕带由y455.33移至y342，下部区域吸收空间，视频不变。`F4-1-playback-1`至`8.png`；`F4-gap-contact.jpg`为2fps抽帧目视，未见塌陷或整屏闪烁。 |
| 逐帧边界检查的限制 | 对上述录屏57.18–73.14秒区间解码 **564帧**，缩至402×874后按视频/浅色背景对比检测边缘：top=115或116、bottom=342或343，严格全等结果 **false**。`frame-measurements.json` / `measure_frames.py`保留原结果；1px差异暂不能区分缩放/压缩/边缘检测误差与真实微小跳动。不能把8次AX相同或2fps检查写成逐像素恒定、所有帧无闪烁的证明；完整录屏供用户复查。 |
| 同句改前/改后与紧凑排版 | `F4-1-before-same-sentence.png`来自10月18日修复轮3真实截图 `verify/V4-position-before-taps.png`，本轮未回装旧App；`F4-1-after-same-sentence.png`为本轮That wasn't a real date原句。该句仅一行，不能单靠这对图证明多行行距；本轮音频 `V7-audio-progress-advanced.png`实际两行英文正常紧凑呈现，AX词框18pt高，不能宣称所有三行长句/超长滚动已GUI覆盖。 |
| 相邻短词与长词命中 | **PASS**。在原句实际逐个点击That/wasn't/a/real/date；Sheet对应that/wasn't/a/real/date，`F4-word-That/wasnt/a/real/date.png`，`video-verified.log`记录每次点击框和Sheet AX（词框高度18pt）。音频programmes→programme正常还原，`V4-long-word-final.png` / `audio-gui.log`；同轮anything也命中。没有用纯几何单测冒充点击结论。 |
| 列表滚动/高亮跟随 | **PASS（本段抽查）**。连续播放录屏中列表随句推进，高亮在实际当前句；音频拖动至后段、前后跳句和滚动找到长词也实际执行。视频及音频截图/对应日志保留。不代表任意长字幕全量遍历。 |
| 竖屏3秒隐藏/画面呼出/暂停保持 | **PASS**。`F4-2-controls-playing.png`、`F4-2-auto-hidden.png`、`F4-2-tap-shown.png`、`F4-2-paused-still-visible.png`，实际静置4秒断言控件仍隐藏或暂停仍显示（3秒精确阈值由自动化测试补足）。`video-verified.log`。 |
| 拖动后重新计时、菜单、查词保护 | **PASS**。播放中scrub后1秒控件在，再过3秒隐藏：`F4-drag-reset-visible/hidden.png`。速率popover展开4秒仍在，选1.5x并关闭后4秒控件隐藏：`F4-menu-held.png`。查词Sheet打开4秒控件保持，关闭后恢复播放：`F4-lookup-held.png`。成功结果 `ChromeFresh.xcresult` / `chrome-fresh.log`。 |
| 全屏控件显隐 | **PASS（实际控件事件与稳定截图）**。进入全屏后播放、静置4秒隐藏；点画面呼出、暂停、再静置4秒仍显示。原XCTest旋转截图裁切，保留但不据其作最终视觉结论；另用独立simctl稳定取图 `F4-fullscreen-stable-hidden.png` / `F4-fullscreen-stable-paused.png`，`FullscreenStable.xcresult` / `fullscreen-stable.log`。未对全屏播放做逐帧尺寸检测。 |
| 回归抽查 | **PASS（列出范围）**。视频两态句间跳转 `F4-regression-sentence-paused/playing.png`；CC切英文不改变底部chip，`F4-CC-independent.png`。在播点词暂停、关Sheet恢复见上述Chrome日志。音频scrub后 **272.61→274.8秒**、高亮跟随，`V7-audio-after-scrub.png` / `V7-audio-progress-advanced.png`；速率文案1.5x及AX更新（导出别名 `V7-audio-rate-1.png`，原attachment名因小数点被xcresult截为该名，图和AX实际为1.5x）。音频两态上一/下一句、首尾边界和长词复验，`V5-audio-*.png`、`AudioGUI.xcresult` / `audio-gui.log`两项通过。抽查未见非预期App崩溃，不保证任意时长无崩溃。 |

### 自动化、构建与覆盖安装

- **Mac 101/101全绿**（MacLookup14 + LingoCore87），`mac-tests.log`；本轮Mac源码未改。Mac Release通过正式脚本clean build并使用固定签名 **0EEE41C8B2328176C2A3AE2A1E805F97BD274857**，`mac-release.log`；strict/deep校验通过，正式入口仅 `build/Lingoholism.app`。
- **iOS 69/69全绿**，原66完整保留；新增3项测试：3秒截止/交互重新计时、暂停/查词/拖动保护、真实Task计时到期（3.3秒等待，无手动expire）。`FinalTests.xcresult` / `ios-final-tests.log`。初版68项结果不是最终计数。UI专项成功结果包另列，不混入69项常规计数。
- 临时GUI脚本保存为 `NavigationTests-QA.swift`、独立全屏取图脚本 `NavigationTests-fullscreen-QA.swift`，常规UITest源恢复原样；真实R2标题/数据未加入产品测试夹具或资源。
- 最后普通iOS App **clean build成功**（`ios-clean-build.log`），验签后覆盖安装同一iPhone17Pro UDID；`ios-install.log`、`install-audit.log`、`artifact-audit.json`。无XCTest插件，两份安装二进制与构建产物SHA256逐一一致。
- 紧邻安装九表行数和全部内容SHA256相同：settings6、local_media0、vocabulary1、notes0、playback_progress2、ai_cache1、playback_daily4、review_events0、local_folders0；`installed-data-before/after.json`。容器UUID改变，未把路径变化说成丢数据。正常GUI操作会改变播放进度、字幕和速率，`state-after-ui.json`记录最终非敏感状态；九表一致只指紧邻覆盖安装，不指整轮没有播放和设置写入。只读审计，不手改用户库，不直接读清Keychain。
- 无卸载、erase、模拟器重置、运行时/GB级下载；没有修改/打开/替换 `/Applications` 旧App或R2-Tools。工具链使用已装Xcode。

### 失败过程与未验证项

初期GUI定位失败包括：Slider值带千分位逗号解析失败、字幕目标离当前位置太远、前次失败留在全屏导致Library不可见、旋转后前后台重复播放按钮导致查询歧义；据实际AX纠正QA脚本。初版产品失败（空白宽度收缩、拖动保护未解锁）已按本轮目标修复后复验。失败 `VideoGUI/VideoRetest/VideoFinal/ChromeGUI/ChromeVerified.xcresult` 与日志原样保留；一次失败后Xcode持续Package Graph，停止该失效构建进程，未循环救环境或重复下载。不要把整个探索过程宣称为所有运行零失败。

本轮未真机安装/点验，用户iPhone17Pro仍待本轮终验；最低iOS17实机、各种Dynamic Type/屏宽、任意超长句内部滚动、全屏连续播放逐帧检测未覆盖。竖屏连续片段有真实录像与有限测量，但逐像素恒定未证实（上述1px差异保留），不把静态图、AX或代码推断当作全帧证明。此前未完成且不在本轮范围的Mac GUI/无字幕媒体GUI等限制仍保留。代码、自动化、构建和可驱动GUI检查完成后停止，等待用户验收指令。


## 2026-10-22 用户验收与授权收尾

用户已在iPhone17Pro验收I2首版与修复轮1–4（“这一版还可以”），明确授权本次提交全部I2、合入main并推送。精确工作区重新运行Mac101/101（14+87）、iPhone17Pro/iOS26.5 hosted69/69均0失败，证据build/QA/I3/I2-closeout/。/.swiftpm/xcode/按用户追加授权加入忽略，生成文件保留本地；QA与真实数据未入仓库。最终提交号/main与远端核对结果由后续I3-Delivery记录。历史未验证项保留，不以本次验收反推最低iOS17/Mac GUI等均通过。
