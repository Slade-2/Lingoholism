# iOS 播放页布局开发交付 · 2026-10-23

- 分支 `codex/ios-player-layout`，基于 main `7f28e300590bf7202f7dc5da4f2bc99213e97a83`；HEAD 未变。所有改动未暂存、未提交；没有推送、合并或 PR。
- 前一模型已完成分支、部分迁移和页面骨架。本轮复核后继续开发，补齐中间状态并完成以下检查。
- `~/workspace/lingoholism/ios-player-layout.md` 在本机指定路径、仓库及主目录同名搜索均未找到。因此实现依据为用户本轮消息的 A/B/C、红线和验收条目；未做方案原文或参考图逐项视觉对照，不能声称已验证参考图一致性。

## 范围对应

| 要求 | 实现与验证边界 |
| --- | --- |
| A1 独立视频播放页 | 隐藏原导航和 Tab 栏；固定宽度×9/16 视频区，画面叠加返回资料库、居中标题、菜单和右下全屏。下方功能条提供原有播放偏好入口（自动跟随、查词暂停）及状态/失败重试，再到列表、底部控件。独立 114pt 当前句带已删除。 |
| A2 画面字幕 | 英上中下、序号徽标与列表同序号；字幕移入视频底部。暂停中央大播放三角。继续调用原 IOSSubtitleWords/查词会话，英中仍按升级前各自时间线显示，间隙不使用列表保留索引。 |
| A3 列表 | 徽标序号 - 小字时间，英文主文本、中文次文本；移除旧列表语言按钮。行背景点按跳播、英文原查词命中层独立。相邻在播切句使用与 Mac G4 相同的 0.25 秒 easeInOut；首次、倒退、跨句长跳和暂停直接定位；手动拖动停止跟随，回当前句恢复。 |
| A4 进度与间隙 | 仅背景观察原 200ms 时钟，CALayer 按 rate 线性插值到句末；暂停/缓冲固定，seek 重算，尺寸变化重画、滚动 origin 变化不重启动画。不增播放计时器。句末至下一句开始保持前行、fraction=1；下一句开始切换并归零。首句前及最后一句结束后无当前行。边界与倒退测试通过。 |
| A5 底部控制区 | 左侧倍速/上一句、居中 56pt 播放暂停、右侧下一句/字幕循环；两端小字时间与可拖 Slider 共用一行（28pt）。沿用 PlaybackControlState/Coordinator seek、flush，不另建播放器。 |
| A6 字幕循环 | 与 Mac 一样：双语→只英→只中→关闭→双语。按钮显示当前态且提供 AX value。仅影响画面字幕，列表不读取任何语言偏好；旧设置页两列表语言开关同时移除，文案说明列表恒双语。迁移细节见下。 |
| A7 全屏 | 返回（收起全屏）/标题/菜单叠加，字幕在底部控制区上方；底部先细进度，再单行控件及退出全屏。右侧中部圆形按钮打开逐句列表右侧弹层；复用同一 IOSTranscript 和同一跟随状态，填充、间隙、点句和查词代码相同。原 3 秒隐藏继续使用；列表、倍速弹层、拖进度分别持有隐藏锁，关闭其中一项不解除其它项。 |
| B 音频 | 同一 16:9 区域展示封面，使用相同顶栏、当前字幕、功能条、列表、底部控制和字幕循环；无音频全屏入口。 |
| C Mac | 仅新增列表专用 TranscriptSubtitleFrame 并替换背景选句来源；间隙保留前句填满。播放器 SubtitleOverlay 继续使用原 PlayerSubtitleFrame，不保留间隙字幕。Mac 其余布局/控件未改。 |

以上为代码实现和自动验证结论；实际滚动、横竖屏、按钮手感、长字幕与大字体视觉效果未做 GUI 终验。

## 字幕偏好迁移与存储

新增 settings 键 `player.subtitle.mode`，值为 `bilingual / english / chinese / off`；UserStore 仅在允许键名单中加入此键，不修改 schema、查词、SRS 或其它数据代码。

| 旧播放器英文 | 旧播放器中文 | 新值 |
| --- | --- | --- |
| true | true | bilingual（双语） |
| true | false | english（只英） |
| false | true | chinese（只中） |
| false | false | off（关闭） |

新键缺失时只写一次新键。两个旧播放器键 `player.subtitle.en/zh` 优先；各键缺失时沿用旧版本语义，回退对应 `subtitle.en/zh`，再回退 true。新键已存在则优先新键；无效字符串读取为双语。循环按钮立即持久化新键。

四个旧键均不删除、不改写；旧列表键仍可读入 legacy 属性供缺键迁移，但不再驱动列表或设置控件。测试以播放器与列表相反的旧值验证映射，循环、重开后逐键检查旧值及查词/跟随/速度值保持。

## 测试与构建证据

证据目录：`build/QA/iOSPlayerLayout/`（Git 忽略）。

- iOS hosted 最终 **86/86**，0 失败、0 跳过、0 预期失败。固定 `Lingoholism测试机` / `93894C3F-DEED-488C-85E9-5602C99ED787` / iOS 26.5 / arm64；Xcode 27.1。`HostedFinal.xcresult`、`hosted-final.log`、`hosted-summary.json` 均保留。
- Mac `swift test` 全量 **135/135 = MacLookup 43 + LingoCore 92**，0 失败。原 134 项保留，新增 1 项；原 iOS 80 项保留，新增 6 项。没有删除测试。旧 `testPlayerSubtitleMigrationAndIndependentImmediatePersistence` 改为循环接口和新键断言，保留迁移/即时保存/重开/列表偏好隔离验证，旧的布尔写接口断言因本轮需求退役。
- 既有自动隐藏测试补充“列表持锁时，另一持锁释放仍不隐藏”的断言。原真实 3.3 秒 timer 测试仍通过。
- `Tools/build_app.sh Release` clean build 成功，固定 R2-Tools Dev / SHA-1 `0EEE41C8B2328176C2A3AE2A1E805F97BD274857`；脚本内证书指纹及 strict/deep 检查通过，结束后再执行 strict/deep 通过。`mac-release.log` 与 `build/signing-info.txt` 为证据。
- 本轮 iOS 宿主 App 与 UI-test runner（仅编译、未执行 UI tests）记录 bundle ID/可执行文件 SHA-256 到 `ios-products.json` 后删除构建副本。build/.build 中 QA 历史目录以外仅保留 `build/Lingoholism.app`；QA 历史副本保持。未启动正式 Mac App 进行 GUI 验收。
- `git diff --check` 通过；无新增生产颜色字面值，iOS 使用现有浅色 palette，未改 token 源或生成结果。

### 新增测试逐项

| 平台 | 测试 | 覆盖 |
| --- | --- | --- |
| iOS | testFourLegacyPlayerCombinationsMigrateWithoutChangingOtherKeys | 四种旧播放器组合、反向列表设置、新键持久化、循环重开、其它键保持 |
| iOS | testSubtitleCycleDefaultsAndSavedModeTakesPrecedence | 新装双语默认、四态顺序与语言可见性、逐态重开、新键优先旧键 |
| iOS | testTranscriptRetainsCompletedRowUntilNextCueStarts | 起止/间隙/下一句归零/倒退、NaN、字幕时间线仍在间隙返回 nil |
| iOS | testProgressLayerInterpolatesAndFreezesInGapAndPause | 原生 CALayer from/to/duration、间隙全宽不动画、暂停固定宽度 |
| iOS | testFollowOnlyAnimatesPlayingAdjacentSentence | 与 Mac G4 相同的邻句/播放条件、非邻句/暂停直接定位、共享跟随状态 |
| iOS | testTranscriptRowRendersBothLanguagesInEveryPlayerModeAndLegacyListState | ImageRenderer 实际渲染：四态且旧列表双 off 时图像相同；与只有英文/只有中文的行图像分别不同 |
| Mac | testTranscriptGapRetainsFullPreviousRowWithoutChangingCaptions | 间隙保留与填满、下一句归零、倒退、首末边界、NaN、播放器间隙仍无字幕 |

测试命令：

```sh
swift test
xcodebuild -project Lingoholism.xcodeproj -scheme LingoholismiOS -configuration Debug -destination 'platform=iOS Simulator,id=93894C3F-DEED-488C-85E9-5602C99ED787' -derivedDataPath build/iOSPlayerLayout -parallel-testing-enabled NO -only-testing:LingoholismiOSTests -resultBundlePath build/QA/iOSPlayerLayout/HostedFinal.xcresult test
Tools/build_app.sh Release
codesign --verify --deep --strict build/Lingoholism.app
```

## 错误、红线与未验证项

- 开发中首次 build-for-testing 因旧测试还直接赋值已退役的 playerEnglish/playerChinese 而编译失败；更新为新循环接口后全量通过。保留 `compile.log`。两次 apply_patch 因上下文不匹配未应用，按现行源码修正后成功，没有留下半个 patch。
- Mac 测试出现既有 contactsd.persistence / NSXPC 4097 系统诊断，测试全绿，未干预系统服务。Xcode 另输出宿主 macOS build number 的 invalidDigitCount 诊断，最终结果包显示无 runtime warnings、全部通过。
- 未新增 Assess、AB Loop、Skip Gap、Mask、Chapters 或其它竞品功能。功能条是既有播放偏好入口与状态/重试；无查词会话、SRS、缓存、导入、网络或用户库格式更改。Core 只增加新字幕设置键的允许名单。
- 所有新增填充与布局代码属于呈现层；没有修改 Core 播放时钟、seek、统计、进度保存或字幕解析。未读取/更改真实字幕文件、Mac 正式库、真实 Keychain 或 R2-Tools。
- 未进行物理设备、真实素材长时播放、VoiceOver 全流程、Dynamic Type 最大字号、真实触控查词与关闭恢复、横竖屏往返/全屏列表手感验收；自动测试不代表这些 GUI 项目通过。GUI 留用户终验。
- 方案原文缺失是参考布局对照缺口；功能条以现有“跟随/查词暂停”偏好入口实现。返回按钮回资料库；全屏返回先收起全屏。这些布局细节需结合原方案及用户体验最终确认。

## 测试轮（2026-10-23，独立回归）

本轮把开发轮未提交工作区当作测试基线；没有改任何功能/产品代码，仅扩展 `AppPreferenceTests.swift`、`PlayerFix4Tests.swift`，并新增 `Tools/verify_player_layout_contract.py` 静态验收脚本。脚本逐项检查 iOS 页结构、旧 114pt 句带缺席、字幕顺序/徽标、列表行、全屏/音频共用入口、控制区按钮、浅色模式、竞品功能名称和七个播放相关源码文件中的硬编码颜色字面量。

### T1 全量回归

| 目标 | 结果 | Flaky / 证据 |
| --- | --- | --- |
| iOS hosted，`Lingoholism测试机` / UDID `93894C3F-DEED-488C-85E9-5602C99ED787`，iOS 26.5 arm64 | **86/86 通过**，0 失败、0 跳过、0 预期失败 | 0 flaky、无重跑。`build/QA/iOSPlayerTestRound/T1-iOS-Baseline.xcresult` 与 `.log` |
| Mac `swift test` | **135/135 通过**（MacLookup 43 + LingoCore 92） | 0 flaky、无重跑。`build/QA/iOSPlayerTestRound/T1-Mac-Baseline.log` |

Mac 日志出现系统 `contactsd.persistence` XPC 4097 诊断，触发它的测试仍通过；没有改动系统服务。T1 全量通过是添加本轮定向断言前的基线结果；加入 T2 的 iOS 配对验收断言后，全量扩展结果见下文。

### T2 方案一致性与定向核验

| # | 结论 | 证据 |
| --- | --- | --- |
| 1 | **通过** | `PlayerView.swift:15–28` 的主结构依次为 16:9 媒体区、功能条、列表、底控；`Tools/verify_player_layout_contract.py:36–50` 明确断言结构、`width*9/16` 和旧当前句带/114pt 尺寸已移除。 |
| 2 | **不通过** | 双语字幕/徽标会拆条。`PlayerView.swift:238–246` 分别按 `coordinator.cues` 与 `chineseCues` 求索引，徽标只在英文字条索引存在时绘制。新增 `testIOSSubtitleAndTranscriptPairingAt669DenseBoundaries`（`AppPreferenceTests.swift:202–233`）在 46,831 次边界与 10ms 样本调用中记录 **2,677** 次不一致。最小复现：英文第 2 句 `806.680–807.280s`，中文第 2 句 `806.679–807.278s`；在 `806.679s` 播放器已取到中文字幕第 2 句，英文索引为空，列表仍保留第 1 行。证据：`T2-iOS-Full.xcresult`、`T2-iOS-J2-Repro-Final.log`。怀疑层级：iOS `IOSCurrentSubtitle` 的双时间线/徽标配对呈现层；未见 Core 合并器需要修改的证据。 |
| 3 | **通过（结构与逻辑）** | `PlayerView.swift:348–363` 行首徽标/时间、英文与中文及点行 seek；`IOSSubtitleWords` 同时用于列表和视频内字幕。`testPlaybackSubtitleWordLookupPausesResumesAndSavesToVocabulary` 验证暂停、弹卡状态、关闭恢复和生词来源字段；实际屏幕点按仍列在 GUI 终验。 |
| 4 | **通过** | iOS `IOSTranscriptFrame` 保留间隙前句，播放器字幕仍按本句时间线消失：`PlayerView.swift:291–304`、`AppPreferenceTests.swift:151–159`。iOS 与 Mac 各用 0.6/2.0/1.2s 句长、0.5/3.0s 间隙，在 10ms 采样核对比例、满填、下一句归零、暂停与 seek；新增测试分别为 `AppPreferenceTests.swift:171–200` 与 `PlayerFix4Tests.swift:107–140`。Mac 原 `TranscriptSubtitleFrame` 测试也通过。 |
| 5 | **通过（结构与逻辑）** | `PlayerView.swift:64–105` 主控为速率、上一句、播放/暂停、下一句、字幕循环；细进度行两端显示时间并使用 Slider seek。Mac 同口径控件在 `PlayerPage.swift:91–128`。真实触控拖动留在 GUI 终验。 |
| 6 | **通过（持久化以重建模型代替杀进程）** | `testFourLegacyPlayerCombinationsMigrateWithoutChangingOtherKeys` 逐一构造旧播放器四组合并验证新模式、旧四键原值保留（`AppPreferenceTests.swift:118–134`）；默认双语、四态顺序与重建读取由 `:135–147` 覆盖。新增渲染用例逐态比较画面可见性（`:258–277`），列表四态恒双语由原 `:241–256` 覆盖。重建模型验证 SQLite 持久化；实际杀进程/重启媒体页列入 GUI 终验。 |
| 7 | **不通过（集成验证缺口，未复现产品故障）** | 代码检查确认全屏用同一 Coordinator、控制器与 Transcript/跟随状态；3 秒隐藏和交互锁有状态测试（`PlayerView.swift:257–270`，`AppPreferenceTests.swift:90–116`）。本轮未通过 UI 自动化真实进入/退出全屏，也未验证播放位置与状态往返、抽屉交互和抽屉内点击；怀疑验证层级为 `fullScreenCover` / 横屏旋转 / SwiftUI presentation 集成，当前没有故障复现。 |
| 8 | **通过（共用逻辑；真实页面手感待验）** | 音频封面、顶栏与当前字幕在 `PlayerView.swift:155–173`；根页面让视频/音频共用功能条、列表与底控（`:18–27`）。字幕四态、密采样填充和播放器控制逻辑与视频共用。真实音频页的连续播放、seek 与布局仍列 GUI 终验。 |
| 9 | **通过** | 静态脚本核验 iOS/Mac 固定浅色、竞品功能名/控件无匹配，七个播放相关修改源码中 token 外硬编码颜色字面量 **0 项**。 |

第 9 条逐个控件清点：

- iOS 功能条：`播放偏好`菜单，菜单内有 `逐句自动跟随`、`查词时暂停`，仅出错时出现 `重试播放`；都是已有 App 行为。
- iOS 竖屏底控：播放速度（0.5×/0.75×/1×/1.25×/1.5×）、`上一句`、`播放/暂停`、`下一句`、`字幕循环`、`播放进度` seek Slider 和两端时间标签。
- iOS 全屏底控：同一组速率/句导航/播放/循环/seek，另有 `退出全屏`；画面还提供 `打开逐句列表` / `关闭逐句列表`。视频与音频顶栏都有 `返回`、`播放菜单`（菜单内为 `设置`）；视频面板另有 `视频横屏全屏` 按钮。
- Mac 底控：`播放/暂停`、`上一句`、`下一句`、`播放速度`、`字幕循环`、`全屏`、seek Slider 和两端时间；错误时另显示 `重试`。
- 未发现 Assess、AB Loop、Skip Gap、Mask、Chapters、Repeat 等竞品功能。颜色扫描结果：七个播放相关源码文件均 **0 条硬编码颜色字面量**；填充与控件颜色使用现有主题/token。

### T2 测试结果与剩余验证

- 扩展后的 iOS hosted 全量 **90/91 通过、1 失败**；唯一失败是上面第 2 条配对验收，不是随机失败。`T2-iOS-Full.xcresult` 为完整结果包。四个其它新增 iOS 定向冒烟（四态实际渲染、10ms 填充、Accessibility 5 长字幕渲染、查词暂停恢复/入生词本）**4/4 通过**，结果见 `T2-iOS-Selected-Final.xcresult`。
- Mac 扩展后 **136/136 通过**（MacLookup 44 + LingoCore 92），无失败、无 flaky、无重跑。`T2-Mac-Full.log`。
- 最初定向测试中的两个夹具错误已只改测试代码：长行视图未给 coordinator 装载行字幕导致索引越界；查词 WAV 写入前未创建测试临时目录。修正后长字幕/查词用例均通过。此次没有改产品代码，也没有把这些夹具错误计作产品缺陷。

### T3 构建与仓库卫生

- `Tools/build_app.sh Release` clean build 通过；固定身份 `R2-Tools Dev` / SHA-1 `0EEE41C8B2328176C2A3AE2A1E805F97BD274857`。最终 `build/Lingoholism.app` 的 `codesign --verify --deep --strict` 通过，Authority 为 `R2-Tools Dev`，CDHash `1bbde41218eaa86aa6b68ef1f45797d0919b5e06`。
- 本轮生成的两个 iOS simulator App bundle 已从 DerivedData 产品目录清理；QA 结果包保留。QA 外 `build/` 中只找到 `build/Lingoholism.app`。
- 分支仍为 `codex/ios-player-layout`，`main` 与 HEAD 均为 `7f28e300590bf7202f7dc5da4f2bc99213e97a83`；工作区改动未暂存、未提交。本轮没有推送、合并或建 PR。`git diff --check` 通过。

### 待用户 GUI 终验

1. iPhone 竖屏真实视频与音频：16:9 尺寸、返回/标题/菜单/全屏覆盖、暂停三角、功能条与底控可点范围、行点按跳播、底控 seek/速率/字幕循环；确认没有独立 114pt 句带。
2. 视频字幕使用轻微错位的中英 SRT，检查每个时刻中英与徽标都对应同一列表行，尤其字幕切换边界及句间隙。
3. 全屏进出往返播放位置/播放状态；等待 3 秒隐藏、点按呼出；列表抽屉开合、抽屉点句跳播/点词查词、生词保存与关闭恢复；确认抽屉填充/间隙。
4. 音频封面页连续播放、暂停/上一句/下一句、seek、四态字幕、列表填充/间隙。
5. 最大辅助字体与超长多行字幕：确认列表高度/换行、视频内字幕不压住底部控制区。自动渲染只验证了内容在 320pt 宽容器内换行和边界，不能替代页面上层遮挡观察。
6. 实际杀进程后重进播放页，确认字幕模式保持；在真实页面从列表与视频字幕分别点词，确认弹卡、暂停/关闭恢复和加入生词本。

## 修复轮 1（2026-10-23，F0–F4）

本节为最新实现与验证结论，覆盖前述开发轮/测试轮有关双时间线字幕、功能栏、标题行与样式的旧描述。基线为测试轮 iOS hosted 90/91（F0 唯一稳定失败）、Mac 136/136；保留之前全部未提交改动。所在分支仍为 `codex/ios-player-layout`，HEAD/main 仍 `7f28e30`。未暂存、提交、推送、合并或建 PR。

### 逐项修复

| 项目 | 根因/实现 | 验证 |
| --- | --- | --- |
| F0 单一配对句 | IOSCurrentSubtitle 原来分别查询合并字幕与 chineseCues；中文仅早 1ms 就会提前换句。新增 IOSPlayerSubtitleFrame，仿 Mac J2 从同一 position（round 到最近毫秒）仅查询一次 coordinator.cues，英文、中文、查词来源 cue 和序号都取同一记录。未改 Core 解析/合并或源字幕。字幕间隙仍不显示，列表保留前句。 | 原 669 条/46,831 次边界与 10ms 采样用例通过，**0 mismatch**。明确断言 806.679s 为整对空、806.680s 为 EN-2/中-2/索引1。 |
| F1 透明媒体 chrome | 共用顶栏、右下全屏按钮及全屏画面按钮无浅色块，使用透明背景、浅色图形与黑色轻阴影（alpha .65、radius 1、y=1）。暂停中央三角去白圆底；全屏底控外层浅色底删除，其播放按钮圆底为透明。字幕序号在媒体上也使用透明底。 | ImageRenderer 实际渲染顶栏和共用全屏按钮，非透明像素覆盖率均 <40%，且图形非空，旧满幅条/白圆块会失败；静态检查确认顶栏透明。 |
| F2 功能区跟随开关 | 删除正常字幕状态宣告，保留加载/缓冲与错误重试。功能区增加唯一新功能按钮“跟随：开/关”；手动暂停显示“跟随：开 · 已暂停”。同一 IOSTranscriptFollowState 在页面/全屏共享 enabled 与 following，关闭优先于手动恢复，开启重置手动暂停并回当前句。列表填充/高亮未依赖开关。原“播放偏好”菜单内部保持原样。 | 默认开、手动暂停、关闭后即便 following=true 仍禁止滚动、重新开启恢复、填充独立推进、全 settings 快照不变均有断言。 |
| F3 列表排版 | 删除固定44pt“逐句字幕”标题行；“回到当前句”仅在手动暂停且会话开关开启时浮在列表上，不占固定标题行。英文 **17pt**（原 subheadline 15pt），中文 **15pt**（原 caption 12pt），随 Dynamic Type 缩放；英/中 tracking **−0.2pt**；时间 caption 12pt，徽标 caption2 11pt。行内间隔8→4pt、行外间隔8→4pt、行padding12→8pt，英文词流换行间隔保持1.5pt。当前行英文/中文使用 `playerCurrentText=#FFFFDC`；非当前行沿用 textPrimary/textSecondary。当前文字按保留索引在间隙继续保持，行背景保留原蓝色填充。 | token sRGB 精确值断言；分别渲染英文行和中文行，当前行均检出精确 ivory 像素，非当前行无该色；源结构断言标题不存在。仅文字当前状态订阅去重索引，原填充背景仍独立观察时钟。 |
| F4 字幕底衬 | 新 IOSCaptionBackdrop 仅包住英中 VStack，黑色 **alpha .65**，内边距4pt，Rectangle **cornerRadius=0**；徽标保持左侧位置且不包入文字底衬。媒体词流 fitContent 返回最长实际换行宽度，避免以容器满宽绘制底衬；竖屏、音频、全屏复用同一组件。 | 原生图像四角均为黑色 alpha≈166/255，radius=0；实际短句字幕渲染的黑底列宽 <容器75%，防止回归整幅宽条。 |

跟随开关只属于页面会话，新页面默认开启，不新增持久化键、不写旧跟随键。旧“播放偏好”菜单仍使用原 `model.autoFollow` 持久化绑定；用户在菜单中显式改变该值时同步改变当前会话开关。页面按钮自身不改变该持久化值，下一次页面会话仍按本轮要求默认开。字幕偏好迁移、四态循环及查词暂停/恢复代码未在本轮改动。

颜色均走 iOS palette：`playerCurrentText`、`mediaOverlayText`、`mediaOverlayInk` 由 `Tools/generate_ios_tokens.py` 生成到 DesignTokens.swift；Mac token/设计包未修改。生产播放源码颜色字面量扫描仍为0。全屏逐句弹层继续复用既有内容列表，本轮透明规则落实到媒体顶栏与画面控件。

### 自动验证、增量与过程错误

证据：`build/QA/iOSPlayerLayout/Fix1/`。

- 固定 **Lingoholism测试机 / 93894C3F-DEED-488C-85E9-5602C99ED787 / iOS 26.5 arm64**：hosted **95/95**，0失败/跳过/预期失败，结果包 runtimeWarnings 空。原91项全部保留，F0转绿，新增4项。`HostedFinal.xcresult`、`hosted-final.log`、`hosted-summary.json`。
- F0 失败用例保留原夹具、边界/10ms采样范围、样本下限和 mismatch 判定/最终断言；旧测试曾在测试内复制双时间线算法，本轮将被测值改接**生产 IOSPlayerSubtitleFrame**，同时新增逐样本与合并时间线期望索引的独立相等断言及上述最小复现断言。没有放宽误差、删边界或跳过失败。
- 新4项：`testMediaHeaderAndFullscreenButtonHaveTransparentBackgrounds`、`testSessionFollowSwitchDefaultsOnOverridesManualPauseWithoutWritingPreferences`、`testTranscriptTitleRemovedAndCurrentBothLanguagesUseExactIvory`、`testCaptionBackdropIsBlackTranslucentSquareAndHugsText`。
- Mac `swift test` **136/136 = MacLookup44 + LingoCore92**，0失败。Mac产品与测试本轮未改动。`mac-tests.log`。
- 静态脚本更新为本轮配对帧接口和布局合同，补标题缺席/当前文字token/透明顶栏/跟随按钮/状态宣告删除断言，其余结构/功能/颜色红线检查保留；全部通过。`static-contract.log`。
- 产品首轮 build-for-testing 成功；新增像素统计断言的长 filter 表达式触发 Swift 类型检查超时，拆成等价 for 循环后编译成功。保留 `compile.log` 与失败的 `hosted.log`；真正执行测试的一次全量即95/95，没有 flaky 或依靠重跑过关。
- 既有 contactsd.persistence 4097、Xcode invalidDigitCount 系统诊断仍见于日志，测试通过；未改系统服务。

### 构建卫生与待验

`Tools/build_app.sh Release` clean build、固定签名 R2-Tools Dev / `0EEE41C8B2328176C2A3AE2A1E805F97BD274857`、证书指纹验证与 strict/deep 均成功，最终再次验签成功。`mac-release.log` 与 `build/signing-info.txt`。本轮 iOS 中间宿主 App/runner 记录 bundle ID 与可执行文件hash后删除；QA历史保留，build/.build 中 QA 外仅 `build/Lingoholism.app`。`git diff --check` 通过。

真实明暗视频背景上的文字辨识度、字幕贴合观感、当前 ivory 文字实际观感、触控跟随开关及手动暂停/恢复、全屏往返和长字幕/最大字号上层遮挡仍留用户 GUI 终验。自动渲染断言覆盖样式与短文本几何，不代表这些整页手感已经人工验收。没有修改查词会话、SRS、数据层、Keychain 或其它偏好迁移；未触碰真实用户库和真实字幕。

## 修复轮 2（2026-10-23，G1–G3）

本节为最新状态，覆盖修复轮1的字幕整体左靠、竖屏常显叠加顶栏/全屏入口及当前文字 ivory 色。基线 iOS hosted 95/95、Mac136/136；继续 `codex/ios-player-layout`，HEAD/main=`7f28e30`，保留前轮所有工作，未暂存/提交/推送/合并/建PR。

| 项目 | 修改与验证 |
| --- | --- |
| G1 字幕整体居中 | IOSCurrentSubtitle 将包住“徽标 + 中英文字底衬”的外层 HStack 在整幅视频中水平居中，内部 VStack 仍 leading，并显式 multilineTextAlignment(.leading)。黑色半透明直角底衬、贴文字宽度及单一配对帧保持。竖屏/全屏复用同组件，外侧padding对称。新增 ImageRenderer 布局测试在320/760pt宽容器核对整个可见块中心距画面中心≤3px，同时核对完整两行文字起点差≤3px；实测行起点分别为125/126px、345/346px（1px差为字形边距）。 |
| G2 自动隐藏统一 | 根因是竖屏顶栏有 `!fullscreen || chrome.visible` 绕过条件，右下全屏按钮仅判断 `!fullscreen`。现在顶栏统一受 chrome.visible 控制，竖屏全屏入口同时判断 !fullscreen 与 visible；添加 opacity transition，沿用0.2秒 easeInOut淡出。点视频统一调用 interact：无论此前显隐都呼出并重新计时，不再立即反向隐藏。播放3秒无操作隐藏，暂停状态常显；lookup/拖进度/弹层持锁沿用原规则。全屏顶栏和底控（含退出全屏）均受同一 visible 控制。竖屏底部主控、功能条、列表布局没有加入隐藏条件。 |
| G3 当前行深橙 | 仅 iOS `playerCurrentText` token 从#FFFFDC改为 **#D9480F**（sRGB 217/72/15），生成器与生成结果同步。既有颜色精确值及英/中实际渲染像素断言同步改为橙色；非当前文字、视频字幕白色、填充蓝色均不改。 |

### 验证与测试增量

- 指定 **Lingoholism测试机 / 93894C3F-DEED-488C-85E9-5602C99ED787 / iOS26.5 arm64** hosted **97/97**，0失败/跳过/预期失败，结果包无runtimeWarnings。原95项保留，新增2项；原颜色测试更新色值并更名为 `testTranscriptTitleRemovedAndCurrentBothLanguagesUseExactOrange`。
- 新增 `testCaptionBlockCentersAsAWholeAndTextLinesStartTogether`：两种宽度的整体居中、两行起始边断言；截图证据为 `caption-320.png` / `caption-760.png`。
- 新增 `testVideoOverlayIdleTapAndPauseShareOneVisibilityRule`：2.999秒仍显示、3秒隐藏、点视频呼出并更新deadline、重复点按重置、暂停常显及继续等待不隐藏。既有真实3.3秒timer、lookup/拖动/抽屉持锁测试仍通过。
- F0原669条、**46,831**次字幕边界/10ms采样仍为0 mismatch；原字幕黑底、透明chrome、跟随会话、查词暂停/恢复、迁移与列表填充测试全部通过。
- Mac `swift test` **136/136=MacLookup44+LingoCore92**，无失败；本轮没有改Mac产品/测试代码。
- 静态检查补充竖屏与全屏共同显隐条件、视频点按interact、字幕整体center与文字leading，并保留其它结构/颜色/竞品红线检查，全通过。播放源码颜色字面量仍0。
- 证据目录 `build/QA/iOSPlayerLayout/Fix2/`：`HostedFinal.xcresult`、`hosted-final.log`、`hosted-summary.json`、`mac-tests.log`、`static-contract.log`。

首轮97项全量中，新增布局测试出现2个断言失败（对应两种宽度）：测试按连续白色像素行分组，把中文字底部的孤立笔画误当第三行，错误比较得到11px差。保存原日志及定向诊断结果后查看实际图像，确认两行起点只差1px；修正测量算法，合并字形内部≤3px的断行，保持原3px对齐容差，并将“至少两行”加强为“恰好两行”。没有修改产品来规避断言。修正测试后的最终全量97/97。失败证据 `Hosted.xcresult`、`hosted.log`、`CaptionDiagnostic.xcresult` 与 `caption-diagnostic.log` 保留，不计作flaky重跑。既有IOSurface/SDK build-number及Mac contactsd诊断保留，不干预系统服务。

### 构建与验证边界

`Tools/build_app.sh Release` clean build成功，固定身份 R2-Tools Dev / SHA-1 `0EEE41C8B2328176C2A3AE2A1E805F97BD274857`、证书指纹及strict/deep校验通过，结束后再次strict/deep通过。日志 `mac-release.log`。本轮iOS宿主/runner中间App记录bundleID与可执行文件hash后清理，QA历史保留；build/.build的QA外仅 `build/Lingoholism.app`。git diff --check通过。

自动验证覆盖渲染几何、显隐状态机/真实timer和视图条件。未用真实触控自动化完整走一遍播放3秒淡出→点视频呼出→暂停常显，也未做横竖屏往返的手感终验；明暗视频上的字幕居中观感、橙色当前文字观感及实际控件淡出/点按仍交用户终验。没有新增持久化键、改查词/SRS/数据层或视频字幕颜色，没有改真实素材/用户库/Keychain。

## 修复轮 3（2026-10-24，H1–H4）

本节覆盖修复轮2的“字幕行左对齐”、当前文字深橙及全屏透明底控描述。基线 iOS hosted97/97、Mac136/136；仍在 `codex/ios-player-layout`，HEAD/main=`7f28e30`。前轮工作全部保留，未暂存/提交/推送/合并/建PR。

| 项目 | 修改 |
| --- | --- |
| H1 框内每行居中 | 字幕文字容器改为 center VStack 与 multilineTextAlignment(.center)。英文 WordFlow 对每个实际换行分别计算宽度与居中偏移，避免只把整个英文视图居中而短行仍靠左。仅 media 样式启用行居中，列表布局不变。徽标改为文字底衬 topLeading 的独立 overlay，上移20pt，并在块顶预留20pt；不占英文/中文行内宽度。黑色半透明底衬仍贴文字、无圆角，竖屏/全屏使用同一字幕组件。 |
| H2 当前文字蓝色 | 仅 iOS playerCurrentText 生成token更新为 **#006DBA**，sRGB **0/109/186**；当前行英中精确RGB与实际像素断言更新。非当前行与视频字幕颜色不改。 |
| H3 全屏底控背景 | 仅全屏分支在“细进度+整行控件+退出全屏”外增加 **黑色alpha .65** 底衬。背景可延伸到左右/底部安全区，控制内容本身仍在安全区内。竖屏叠加控件、全屏自绘顶栏保持透明；原3秒隐藏/呼出规则保留。 |
| H4 真全屏黑边 | 根因：fullScreenCover内没有显式黑底，播放器原来尊重安全区且使用浅色底。现在全屏根容器黑色背景 ignoresSafeArea，隐藏系统状态栏和持续系统覆盖层；原生视频层仅在fullscreen=true时跨越container安全区并使用黑色UIView底色。播放器层覆盖完整视口，保持原 resizeAspect，必要的比例留边为黑色，不裁切视频。竖屏不忽略安全区、页面底色不变。 |

### 测试、证据及错误

- 固定 **Lingoholism测试机 / 93894C3F-DEED-488C-85E9-5602C99ED787 / iOS26.5 arm64** hosted **100/100**，0失败/跳过/预期失败，结果包runtimeWarnings为空。原97项保留，新增3项；两个旧用例随本轮授权更改断言目标及名称。
- 旧字幕布局用例更新为 `testCaptionLinesCenterIndependentlyWithOrdinalAboveText`：320/760pt两种容器，文字底衬中心距画面中心≤1px；每种语言的字形行中心与底衬中心≤3px，并断言徽标存在于文字底衬上方、靠块左侧。替换了已被H1撤销的“英中起点相同”断言，未撤销整体居中验证。截图 `caption-320.png` / `caption-760.png` 已保存并查看。
- 旧颜色用例更新为 `testTranscriptTitleRemovedAndCurrentBothLanguagesUseExactHighlightBlue`：token RGB精确值、分别渲染英文/中文当前行的蓝色像素以及非当前行不使用该色均通过。
- 新增 `testMediaWordFlowCentersEveryWrappedEnglishLine`：英文至少两行，逐行字形中点与160pt容器中心≤4px（含字体边距），验证英文换行居中。
- 新增 `testFullscreenControlsBackingIsBlackTranslucent`：底控背景左上/中间/右下实际渲染像素均为黑色、alpha约166/255（.65），防止透明或浅色背景回归。
- 新增 `testFullscreenSafeAreaEdgesAreBlackAndPlayerFillsViewport`：原生 UIHostingController / UIWindow，强制额外安全区 top12/left48/bottom16/right48，确认安全区实际非零。断言 AVPlayerLayer 所在原生UIView转换后的bounds覆盖完整760×360视口（四边误差≤1pt）；截图四角、左右中部均为不透明黑色，未出现白条。测试不触发实际旋转，测试结束关闭自己的窗口。
- Mac `swift test` **136/136 = MacLookup44 + LingoCore92**，0失败。本轮Mac代码/测试未改；原F0 **46,831**次配对采样仍零错配，自动隐藏、查词、迁移、列表填充、透明竖屏控件等旧回归均通过。
- 静态脚本更新为行center+独立徽标、全屏底衬及全屏根背景/原生层跨安全区的合同，既有结构/按钮/浅色/颜色红线检查保留，全部通过；播放源码token外颜色字面量0。
- 初次hosted构建失败因新增原生层测试忘记 `import AVFoundation`，AVPlayerLayer类型不可见。仅补齐测试import后全量实际执行一次即100/100；失败编译日志和结果包保留，不是删除断言/放宽后过关或flaky重跑。
- 证据目录 `build/QA/iOSPlayerLayout/Fix3/`：最终 `HostedRun.xcresult`、`hosted-run.log`、`hosted-summary.json`、`mac-tests.log`、`static-contract.log`，初次编译失败为 `Hosted.xcresult` / `hosted.log`。系统IOSurface/SDK build-number、contactsd诊断保持原样，未干预系统服务。

### 构建与用户终验

`Tools/build_app.sh Release` clean build成功，固定 R2-Tools Dev / SHA-1 `0EEE41C8B2328176C2A3AE2A1E805F97BD274857`，证书指纹与strict/deep通过；最终再验签成功。日志 `mac-release.log`。本轮iOS宿主/runner中间App记bundleID与可执行文件hash后清理，QA历史保留，build/.build的QA外仅 `build/Lingoholism.app`。git diff --check通过，未启动正式Mac App冒充GUI验证。

全屏安全区断言基于原生宿主的强制安全区和空播放器，不代表已验证真实视频解码、系统旋转动画中的每一帧或硬件系统栏行为。真实明亮视频下的黑色底控、横竖屏往返无白条、系统覆盖层隐藏、徽标/多行字幕及最大字号的整体观感仍由用户终验。没有新增偏好键，没有改Core、查词会话、SRS、统计或数据层，没有改真实媒体/字幕/用户库/Keychain。


## 收尾（2026-10-24）

- 唯一交付提交：`38c8dc4b825d44e9d02683745c191cb5102b0529`（`Redesign iOS player layouts and sync Mac subtitle gaps`），包含范围 A/B/C、字幕循环与偏好迁移、修复轮 F0–F4/G1–G3/H1–H4及其测试与交付记录。
- 合并前再次确认本地 `main` 与 fetch 后 `origin/main` 均为 `7f28e300590bf7202f7dc5da4f2bc99213e97a83`；提交以 `--ff-only` 快进到 `main`。
- 合并后在 `main` 全量验证：Lingoholism测试机 `93894C3F-DEED-488C-85E9-5602C99ED787` hosted **100/100**，0失败/跳过、runtimeWarnings为空；Mac `swift test` **136/136**（MacLookup44 + LingoCore92）。静态布局合同脚本通过。日志与结果包在 `build/QA/iOSPlayerLayout/Closeout/`。
- `Tools/build_app.sh Release` clean build成功；固定身份 R2-Tools Dev，SHA-1 `0EEE41C8B2328176C2A3AE2A1E805F97BD274857`，独立 `codesign --verify --deep --strict` 通过。QA外仅有 `build/Lingoholism.app`；本次iOS宿主/runner已记录bundle ID与可执行文件SHA-256并清理。
- `git push origin main` 成功；推送后 `git ls-remote origin refs/heads/main` 与本地 `main` 均为 **`38c8dc4b825d44e9d02683745c191cb5102b0529`**。分支 `codex/ios-player-layout` 保留且指向同一提交。
- 本节按流程在推送后追加，且 `agent.md` 的收尾状态行同步修改，因此这两处收尾文字目前是本地未提交更改；功能/测试/工具交付均已包含在上面的唯一提交。未暂存的 `Docs/Task-iOS-Player-Layout.md` 未列入本次提交范围，仍保持未跟踪。真实视频旋转过程、系统栏、亮画面控件可读性及整页触控观感继续留用户GUI终验。
