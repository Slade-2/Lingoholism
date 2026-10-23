# I3 交付记录

## I2 授权收尾（2026-10-22）

I2首版、修复轮1–4及V4点词命中修复全部以 **ee6fd60d3316a481b324530ea541c1d5b2cdc791** 提交。收尾前确切工作区Mac101/101（14+87）、iOS69/69全绿；证据build/QA/I3/I2-closeout/。用户授权忽略/.swiftpm/xcode/，文件保留本地；提交后git status干净。main快进至同一SHA，推送origin成功；ls-remote核对origin/main=ee6fd60d3316a481b324530ea541c1d5b2cdc791，与本地main完全相同。没有PR。从更新后的main新建codex/i3-vocabulary，I3成果留工作区，不提交/推送/合并。

## I3 实现与验证（2026-10-22代码交付）

本段使用iOS设计包Handoff/状态矩阵与Mac已落地行为。词条详情、完成页、四档评分、设置等Spec-only/Needs visual页面不宣称有像素级稿。颜色只来自现有Mac语义主题。模拟器GUI由Codex执行，真机用户终验。


### 逐项实现与验收对照

| 范围 | 实现与验证 |
|---|---|
| 词汇列表 | 单词、IPA、短英/中释义、真实来源媒体名；全部/待复习/星标/来源筛选、搜索原词/词形/释义/来源、星标与系统美式发音。列表及筛选/搜索均有实际GUI操作，待复习空结果另验；发音按钮实际点按，听感未验证。 |
| 手动添加/删除 | ECDICT异步查词、词形还原、lemma唯一幂等保存；详情与长按删除均有确认入口，删除沿用核心，只移除词条，复习事件保留。GUI实际添加perspective、按手动来源筛选、进详情并确认删除；保存/星标/删除历史统计有模型自动化。 |
| 词条详情 | 完整释义、已有AI解释、双语原句、来源与时间、星标/删除、原句回放。无来源/缺失媒体诚实提示。按需解释复用LookupServices及DeepSeekExplainer，结果持久于ai_cache，不覆盖原收录记录；命中仍先于Keychain/网络。新详情缓存回读有模型测试，真实DeepSeek联网未在本轮重复。 |
| 原句回放 | Mac/iOS用共享VocabularyPlaybackSource判断来源可用性；iOS选择真实媒体ID，加载同一个PlaybackCoordinator，调用既有playSentence，精确跳句首并句末暂停。详情与复习两条GUI路径实际播放隔离PCM素材；自动化验证路由、位置、同一AVPlayer、句末暂停及媒体移除。 |
| 复习 | Mac原队列生命周期下沉为LingoCore.ReviewSessionState，两端复用；dueAt≤now，dueAt升序、相同时UUID升序。揭示后方可评分、成功事务落盘后才出队；跨Tab保留当前卡/揭示状态，日期变化/删除当前卡按既有Mac规则处理。SRS公式和UserStore.gradeVocabulary事务不改。 |
| 四档/完成/徽标 | Again/Hard/Good/Easy原顺序2×2，各自间隔取SRSScheduler。真实到期数徽标在保存/评分/前台/定时刷新；完成页显示本轮数量、真实经过时间和返回词汇本/学习入口。无到期诚实空态。GUI完整四次点按、2×2几何断言、完成4词/用时、返回与无到期均通过。 |
| 首页 | streak、本日/本周秒数及词数均来自UserStore和LearningStatistics；继续学习/本周常学/我的内容沿用真实ContentCatalog，不补造推荐或数字。GUI从无播放记录到真实播放后出现继续学习卡；当前素材也出现在本周常学和我的内容，3处均属预期。 |
| 播客发现 | 沿用Library播客（audio）类型筛选与搜索，不新建发现页。实际点筛选、搜索无结果、输入QA恢复结果并打开音频。 |
| Settings | 保留独立Keychain管理、缓存容量/占用/清除入口、逐句跟随与查词暂停。英文/中文字幕仍属于底部组，与播放器CC独立，即时落盘及OSLog保留。默认速度改为与Mac相同：即时更新已有播放器，并持久用于新打开媒体。关于页读实际Bundle版本和词典manifest，展示skywind3000/ECDICT/MIT原署名与版权文件。 |

所有新界面沿用iOS包几何与Mac语义主题，没有硬编码色值、概念海报背景或产品示例数据；详情、完成、设置、四档等无冻结视觉稿，不宣称像素级设计验收。I4同步未进入本轮。

### 两端同输入同输出（硬门槛）

同一份`ReviewParityTests`种子生成器分别在**原生Mac XCTest**和**iOS hosted XCTest**执行：固定UUID、完整调度状态、dueAt、now=`2026-10-22T12:00:00Z`、UTC ISO8601 calendar；反序插入5词，4词到期、1词未来。统一日历也是输入的一部分，避免把时区/周起始不同误当相同输入。

到期队列严格为UUID尾号1/2/3/4（alpha/bravo/charlie/delta），第3/4词同刻到期按UUID排序，future不进入。四档依次提交：

| 词 | 评分/初始历史 | 下次间隔（秒） | 两端下次到期（UTC） |
|---|---|---:|---|
| alpha | Again / 新词 | 60 | 2026-10-22 12:01:00 |
| bravo | Hard / 原间隔172800、ease2.2、repetitions3 | 207360 | 2026-10-24 21:36:00 |
| charlie | Good / 新词 | 86400 | 2026-10-23 12:00:00 |
| delta | Easy / 新词 | 216000 | 2026-10-25 00:00:00 |

**最终JSON完全相等**，不只比较格式化日期，还比较逻辑种子、队列、interval/ease/repetitions/lapses。`mac-parity-delivery.json`、`ios-parity-delivery.json`、`parity-comparison.json`。评分事件自身是各自新生成UUID，不要求两次独立执行生成同一事件UUID。

统计种子也写入隔离SQLite，再经`dailySeconds()`读取。手算：本周一至周四120+180+60+240=**600秒/10分钟**；今日240秒=**4分钟**；另有周日600秒，18日至22日连续5天，**streak=5**。两端断言及JSON一致，没有用UI硬编码数字代替统计。

#### 对照发现的REAL精度问题：红→绿

旧SQLiteDatabase.rows对所有列调用sqlite3_column_text。系统SQLite版本对REAL格式化不同：Hard后的同一已存ease，Mac读为2.0500000000000003、iOS读为2.05，相差一个二进制最低位；初步到期时间相同，严格状态对照不相等。

先加强完整ReviewState断言并新增精确REAL往返测试。旧实现iOS3个对照测试中**2处断言失败**，`PrecisionRed.xcresult` / `precision-red.log`；bitPattern实际4611798608418072166、预期4611798608418072167。修复仅在核心读取层：**先查列类型，REAL直接sqlite3_column_double，再用Swift转字符串**，避免平台文本舍入。没有改SRS公式、精度阈值或放宽断言，也没有迁移/重写用户数据。最终完整状态/JSON严格一致，全部回归通过。

#### 默认速度接线与1.25x文案：红→绿

检查Mac RootWindowView后确认设置速度会即时作用到现有coordinator；iOS旧setter只存偏好。新增iOS测试，原实现实际仍0.5而非设置后的1.25，`SpeedRed.xcresult` / `speed-default-red.log`。修复在模型即时保存后更新同一coordinator.rate，保留暂停/播放意图。

既有共享速率文案测试增加1.25x与无障碍断言，原`%.2g`显示1.2x，**2断言红**，`speed-label-red.log`。共享显示值及iOS菜单改用3位有效数字；Mac原Picker已有两位小数，不需改。最终模型接线与旧的双向速率断言全绿，GUI实际验证“已加载播放器→设置1.25→立即回播放器1.25x→终止重开偏好1.25→新打开媒体1.25x”。

### 自动化与构建证据

- **Mac 104/104 = MacLookup14 + LingoCore90**，原101完整保留，新增3个核心测试（种子队列/四档/统计、会话导航及失败不出队、REAL精确往返）。`mac-tests-accepted.log`。Mac既有联系人/CoreData4097系统警告仍在，不屏蔽、不读取通讯录，断言全绿。
- **iOS 78/78 hosted**，原69完整保留，新增同一3核心+6模型测试：四档接线/落盘/徽标；ECDICT手动幂等；星标/删除保留历史；详情回放路由/seek/句末/缺失；详情精确原句AI缓存；默认速度即时应用与持久化。另扩展既有速率文案断言，未删/削弱旧断言。
- **原导航GUI 2/2全绿**，仍保留原方法和验证目标，入口更新为齿轮/添加单词。现使用独立临时用户目录，不修改实际用户数据。`AcceptedTests.xcresult` / `ios-tests-delivery.log`（78 hosted与2 UI分开计数）。
- **5个专项GUI用例**分别通过，见下一节；不要将探索失败包整体说成全绿。
- **Mac Release固定签名clean build通过**：`mac-release-delivery.log`，证书SHA1 `0EEE41C8B2328176C2A3AE2A1E805F97BD274857`，strict/deep与证书指纹校验通过；唯一正式入口`build/Lingoholism.app`。
- **普通iOS App最终clean build通过**：`ios-app-delivery.log`。覆盖同一17Pro UDID，无卸载/erase/清数据；无XCTest插件，安装二进制两份SHA256与构建产物一致。`ios-install.log`、`install-audit.log`、`artifact-audit.json`。
- 安装前后九表行数/内容SHA256全部相同：settings6、local_media0、vocabulary1、notes0、playback_progress2、ai_cache1、playback_daily4、review_events0、local_folders0；`installed-data-before/after.json`。容器UUID改变，不能宣称路径不变。修正隔离后的后续GUI/测试到最终安装前，九表也与此前普通安装后的摘要一致（`before-speed-*`与audit扩展字段）。这不抹去下述首轮误改/恢复过程。
- 临时专项脚本保存`NavigationTests-all-QA.swift`等；产品测试源恢复为2个常规导航测试。QA种子、30秒真实PCM/双语SRT、脚本及截图均只在build/QA/I3，不打包进App、不进Git。App测试目录入口只在**DEBUG且Simulator**存在，物理iPhone与Release不提供；hosted单测也跳过实际服务启动。

### 模拟器动态GUI结果

设备：iPhone17Pro / iOS26.5，UDID `9CF40240-90B0-47FF-8A9A-AF778E8DB823`。通过XCUITest合成真实点击/滚动/输入，保存AX与原生截图。**成功功能取证使用隔离种子与真实AVPlayer播放的本地PCM，不是用户真实R2内容或真机**。每个专项先验证4词基线，失败就不继续写操作。

| 用例/结论 | 真实步骤与关键证据（均相对build/QA/I3） |
|---|---|
| 复习全流程 **PASS** | `GUIIsolated.xcresult`中的testI3ReviewReplayAndAllFourGrades（单独25.611s通过），`gui-isolated.log`。点卡揭示，四档2×2几何与各间隔，原句从2秒播放至5秒自动暂停，回Review当前卡/已揭示状态保持，再分别点Again/Hard/Good/Easy，完成4词、用时0:17、返回词汇本。`I3-review-front.png`、`I3-review-four-grades.png`、`I3-review-original-replaying.png`、`I3-review-original-end-paused.png`、`I3-review-rating-*.png`、`I3-review-complete.png`。 |
| 词汇管理/详情回放 **PASS** | `GUIFinal.xcresult` testI3VocabularySearchStarSourceAddDeleteAndDetailReplay（40.244s通过），`gui-final.log`。星标筛选，ran搜索、无结果、恢复全部，手动添加perspective、手动来源筛选、详情/删除确认/删除后空结果，再选run详情原句回放到正确媒体/2秒起点。`I3-vocabulary-list.png`、`I3-vocabulary-starred.png`、`I3-vocabulary-search-derived.png`、`I3-vocabulary-search-empty.png`、`I3-vocabulary-manual-added.png`、`I3-vocabulary-source-manual.png`、`I3-manual-word-detail.png`、`I3-delete-confirmation.png`、`I3-vocabulary-deleted.png`、`I3-detail-before-replay.png`、`I3-detail-replaying.png`。 |
| 设置/关于/播客搜索 **PASS** | `GUIVerified.xcresult` testI3SettingsLibraryPodcastsSearchAndAbout（29.227s通过），`gui-verified.log`。设置关底部英文，关于页实际版本/ECDICT/MIT；Library点播客、搜索nomatch空态、搜索QA恢复音频并打开，底部英文关而CC英文仍选中。`I3-settings-subtitles.png`、`I3-settings-cache-about.png`、`I3-about.png`、`I3-library-podcasts.png`、`I3-library-search-empty.png`、`I3-settings-bottom-off-CC-on.png`。缓存与密钥管理实现沿用I1/I2，本轮不重新录入/删除密钥或清实际媒体缓存。 |
| 无到期/真实继续学习 **PASS** | `GUIFinal.xcresult` testI3EmptyAndContinueLearning（17.726s通过）。4词全部未来到期的隔离种子，Review显示今天没有待复习；实际打开音频播放>1.5秒、暂停、回Home出现继续学习，另外本周常学与我的内容仍在。`I3-review-no-due.png`、`I3-home-continue-after-real-playback.png`；初始真实种子统计`I3-home-statistics.png`。 |
| 待复习筛选/发音/默认速度链 **PASS（发音只确认点按）** | `SpeedGUIVerified.xcresult`（37.054s通过），`speed-gui-verified.log`。待复习筛掉4个未来词、全部恢复、点朗读run；已加载音频设置1.25，返回即时显示1.25x；终止/重开后设置仍1.25，再打开音频仍1.25x。`I3-vocabulary-due-empty.png`、`I3-vocabulary-speech-tapped.png`、`I3-speed-existing-player-1p25.png`、`I3-speed-persisted-after-restart.png`、`I3-speed-default-1p25-player.png`。xcresult对带小数点附件名拆分，1p25为原PNG的清晰别名，无绘制/改图。 |

### 首轮隔离配置失误及恢复（已向用户报告）

首轮GUI入口受`#if DEBUG`保护，但生成工程的iOS Debug配置未定义DEBUG，所以传入的隔离目录被忽略，实际打开了原库（1词purse）。该轮**没有成功评分、添加、删除或播放素材**；设置操作将原库底部英文字幕从true改成false。`gui-isolation-error-preferences.log`记录对应进程的OSLog old=true/new=false；不能把这一轮写成隔离测试或零真实数据改动。

之后通过**正常GUI设置**将英文恢复true，未直接UPDATE用户库；`RestoreOriginalFixed.xcresult` / `restore-original-fixed.log`、`I3-original-English-restored.png`。只读审计确认四字幕偏好true、词汇1、复习事件0，`original-data-after-restore.json`。设置updated_at及正常启动的R2最近同步时间可能随操作变化，未伪造恢复历史时间戳。

修正iOS Debug编译条件，保留物理设备/Release禁用测试入口；专项脚本增加操作前4词基线门槛，常规2测试也改用独立临时目录，并使hosted单测不启动真实服务。之后所有专项写操作发生在build/QA/I3/GUI-*，原库后续摘要未再变化。

### 其它失败过程与限制

- 两次SpringBoard Busy/preflight启动失败后实际停止模拟器尝试并向用户报告；用户回复“现在应该可以测试了”后恢复，iOS76最初通过，随后新增精度/速度覆盖最终78通过。没有重置/erase/卸载、GB级下载或轮询等待救环境。测试后设备Shutdown时仅一次正常CLI boot；未下载runtime。
- 首次新UI编译发现多个@State合并声明不被当前宏接受，拆成单独声明；临时GUI脚本把Element当Query的lastMatch误用已纠正。失败结果与日志保留。
- GUI定位曾受未滚入Form、静态文本AX类型、音频CC实际为选中Button而非Switch、不同Tab的旧设置/BackButton命中影响；按实际AX修正脚本。ran还合法匹配hard释义中的transmitted，不应断言hard消失；Home同一素材在三个真实分区出现，原预期2条也有误。修的是错误的脚本假设，未改产品搜索/分区规则来凑测试。
- 真机本轮未安装/验收；新详情AI真实联网与声音听辨、VoiceOver完整流程、各Dynamic Type/窄屏/语言组合未覆盖。只在列明模拟器与隔离素材上验证动态流程，不能冒充用户真机或真实R2功能复验。
- 用户指定三项遗留继续保持**未验证**：Mac主控制行上一句/下一句GUI目视；无字幕媒体句按钮禁用GUI；iOS17最低系统真机运行。本轮不宣称顺手解决。
- I2修复轮4连续录屏曾有1px边缘检测不确定性，历史记录保留；I3未重新做视频逐帧检测，不覆盖该限制。

代码、测试、构建和上述可驱动GUI范围已完成。I3全部留在`codex/i3-vocabulary`工作区，HEAD仍为I2的ee6fd60；未提交、推送、合并或建PR，等待用户真机验收。

## I3 收尾（2026-10-23）

用户确认已在模拟器测试I3并验收。本次收尾依用户决定，以I3交付时的自动化与GUI结果（iOS78/78全绿、GUI专项通过）及今日当前工作区Mac复验104/104全绿为依据；Mac日志为`build/QA/I3/i3-closeout-mac-tests.log`。用户明确取消本次iOS复跑，并知情指示直接提交、合入及推送。

本机Xcode27.1的`simctl list devices`将指定iPhone17Pro（UDID `9CF40240-90B0-47FF-8A9A-AF778E8DB823`）列在iOS26.5 unavailable分组，提示runtime profile not found；设备目录不存在，`simctl get_app_container`返回Shutdown。曾启动一次指定设备的`xcodebuild test`，但仅创建结果包，约半分钟没有构建/测试输出后停止，退出码130；日志`build/QA/I3/i3-closeout-ios-tests.log`。**本次iOS复跑未执行出测试结果**，不将该尝试计作通过或断言失败，也没有下载runtime、重置或擦除设备。合并依据是I3交付时的iOS78/78与GUI专项通过结果，用户知情并授权继续。

用户要求只读核对的四个字幕偏好因同一模拟器容器不可访问，当前值**未能核对**。历史`original-data-after-restore.json`记录播放器英/中=true/true、底部英/中=true/true；I2修复轮4末记录为播放器=true/true、底部英=true、底部中=false。历史值不能代表当前状态；本次没有修改数据库，差异原因不明。

本次仍保留三项未验证记录：Mac主控制行GUI目视、无字幕媒体句按钮禁用GUI、iOS17真机门槛。用户本次验收依据为2026-10-23模拟器测试。

I3实现与交付记录以 **113840acf3a776a24d13fbf29d1f0aa61ca436eb** 提交；`main`从I2基线`ee6fd60d3316a481b324530ea541c1d5b2cdc791`快进到该提交，推送成功，推送后`ls-remote origin refs/heads/main`回读同一SHA。本段收尾说明随后以文档记录提交补入main；最终远端HEAD以该收尾提交的核对结果为准。
