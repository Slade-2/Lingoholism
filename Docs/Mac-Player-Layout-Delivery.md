# Mac 播放页布局改版 · 开发交付

日期：2026-10-23。验证范围采用用户续跑「路径 B」：Mac 自动化与正式构建全验，iOS 仅代码改动和 generic device clean build；iOS hosted 测试及覆盖安装审计留到合并前。GUI 手感由用户验收。

分支：`codex/mac-player-layout`。基于指定 main / HEAD `302c3a932270c93e7afd5601130fd9b9fba78177`，未提交、未推送、未合并、未建 PR。唯一正式测试入口：`build/Lingoholism.app`。

## 10 条编号需求

| 编号 | 状态 | 实现文件 / 位置与行为 |
| --- | --- | --- |
| 1 | 已实现，GUI 待验 | `Sources/LingoholismMac/PlayerPage.swift` / `PlayerPage`：上方主区与右栏横排，底部共用工具栏横贯内容区。视频保留 NativePlayerSurface 与英中堆叠的 SubtitleOverlay；取消影院模式切换，保持本轮规定的分栏结构。 |
| 2 | 已实现 | `PlayerPage`：删除视频下方的 TranscriptView，只在右栏保留一份逐句列表。视频下方没有其他面板。 |
| 3 | 已实现，拖动手感待验 | `PlayerPage` / GeometryReader 与分隔线 DragGesture；`AppModel.swift` / `transcriptFraction`、`clampedTranscriptFraction`、`setTranscriptFraction`。默认右栏占可分配内容宽度 1/3，1/4–1/2 限制；8pt 可命中分隔区，拖动实时显示、结束持久化；键盘无障碍可调宽度。SQLite 键 `mac.transcript.fraction`，音视频共用，重启恢复，非法/非有限值回到默认。 |
| 4 | 已实现，GUI 待验 | `PlayerPage.swift` / `PlaybackControls` 移到左右内容区下方。保留进度/当前总时长、上一句、播放暂停、下一句、速率、音量、全屏原有绑定及 coordinator 调用；旧字幕 popover 换成循环按钮。 |
| 5 | 已实现，GUI 待验 | `PlayerPage(audio:true)` 共用同一分栏与工具栏，主区只放封面、标题和当前句；删除主区笔记与重复列表。右栏保留字幕、词汇标签，查词详情仍在词汇标签呈现。 |
| 6 | 已实现 | `PlayerPreferences.swift` / `MacSubtitleMode`、`SubtitleModeButton`：双语→只英→只中→关闭→双语，按钮文字及 AX value 显示当前态。`AppModel.swift` 用 `mac.subtitle.mode` 持久化，缺失/非法时默认双语；当前句与 TranscriptView 同时读取该状态。`PlayerPage.swift` 删除旧 chips、字幕菜单及两路 E/C 切换，S 共用循环；全屏仍切换同一 NSWindow，使用同一状态。设置页处理详见下节。 |
| 7 | 已实现，iOS 真实库迁移押后 | 删除 `Sources/LingoholismiOS/NotesView.swift`，`PlayerView.swift` 去笔记分区/入口及空态文案；Mac `PlayerPage.swift` 去 NotesPanel/标签，`Pages.swift` 清除旧骨架笔记入口，`QACapture.swift` 去笔记 CRUD。LingoCore `PlaybackCoordinator.swift` 删除 notes 属性与读写方法；`UserStore.swift` 删除 Note / CRUD / 建表索引，现有事务内 DROP TABLE IF EXISTS notes 并升级 schema5。notes 及其索引随迁移删除，无兼容保留。测试增减见专节。 |
| 8 | 已实现，视觉待验 | `PlayerPage.swift` / `TranscriptView` 与 `TranscriptText.swift`：每句英文/中文独立文本块，英文 15pt semibold / textPrimary，中文 12pt regular / textSecondary，语言间8pt、行距4pt、句卡16pt内边距与8pt间隔。沿用当前句背景与时钟订阅、自动跟随/手动滚动暂停跟随/回当前句；时间码、空白及中文单击继续跳播。 |
| 9 | 已实现，真实鼠标手感待验 | `TranscriptText.swift`：NSTextView + 显式 TextKit 1；原生选区、UTF-16 命中、换行、键盘选择和 Copy。英文无拖动单击调用原有 `WordLookupModel.select`，悬浮调用原有 hover/leave/region 方法；词卡锚点仍接 WordAnchorKey。收到任意原生 dragged 事件即判为选字，含1pt小拖动；结束不查词/不跳播。英文、中文均可拖选并 Cmd+C。选字会暂停列表跟随，重绘高亮不清选区；保留逐词无障碍查词动作。视频叠层原 SubtitleWords 不改。 |
| 10 | 已遵守 | 播放核心只删笔记相关字段/调用/方法，进度与学习时长计算、查词会话/词典、SRS、统计均未改。`WordLookupModel.swift`、`WordPopover.swift`、LingoCore Lookup 会话/Review/SQLite 等无差异。右栏词汇标签保留；所有新增颜色使用既有 LingoColors token，DesignTokens 无改动，没有做深色模式。 |

## 设置页与偏好处理

`Sources/LingoholismMac/SettingsView.swift` / 「播放与字幕」将原来的两个默认语言 Toggle 替换为一个「字幕显示」循环按钮，与播放页共用即时状态并持久化。首次使用新模型默认双语，后续启动恢复最后状态。

Mac 不再读取或写入旧 `subtitle.en` / `subtitle.zh`；不将旧的两路组合自动迁入新键，以满足新模型默认双语。旧值保留不删除。iOS 的 `subtitle.en`、`subtitle.zh`、`player.subtitle.en`、`player.subtitle.zh` 四键、两组 UI 与加载/保存逻辑均保持原样；`IOSAppModel.swift`、iOS `SettingsView.swift` 无改动。新增 Mac 测试将四键设为混合值，循环/重载 Mac 模型后逐键确认未被改写。

`Tools/generate_project.py` 及生成的 `Lingoholism.xcodeproj/project.pbxproj` 已同步新增 Mac 源码、移除 iOS NotesView，并把两项共享迁移测试加入 iOS hosted target。

## 自动化测试计数与逐项增减

| 范围 | 开始基线（本轮重跑） | 最终结果 | 变化 |
| --- | --- | --- | --- |
| MacLookupTests | 14/14 | 21/21 | +3 PlayerPreferenceTests，+4 TranscriptTextTests |
| LingoCoreTests（Mac） | 90/90 | 92/92 | +2 UserStoreMigrationTests |
| Mac 合计 | 104/104 | **113/113，0 failures** | +9；无整项用例删除 |
| iOS hosted | 历史基线78，本轮未跑 | **未运行** | 源码清点预计80=原78+迁移2；不是通过计数 |

第7条导致的既有测试调整逐项如下，其余断言保持：

1. `PlaybackTests.testPlaybackAndNotesSurviveReopening` 改名 `testPlaybackSurvivesReopening`：删除笔记创建/更新/删除代码及两处笔记断言；完整保留重开后位置90000ms、累计学习5秒断言。方法数不变。
2. `PlayerIntegrationTests.testSharedNotesPersistAndProgressRestoresWithoutSeekCountingStudyTime` 改名 `testProgressRestoresWithoutSeekCountingStudyTime`：删除笔记操作和三处笔记断言；完整保留媒体数量、600ms进度及 seek 不计学习时长的 <0.5秒断言。Mac 与 iOS 共用，方法数不变。
3. `FoundationTests.testUserDatabaseSchemaPersistenceAndNoSecrets`：移除要求 notes 存在的检查，增加恰好8表、notes不存在，并补齐 local_folders / review_events 的通用字段检查；原有偏好、UUID、秘密拒写等断言保留。方法数不变，仅 Mac target 原有此文件。
4. `IOSFoundationTests.testSchema3MigrationPreservesMacBookmarksAndAddsManagedFilename`：最终版本预期4改5；原书签精确一致和新增字段为空断言保留。方法数不变，Mac/iOS共用。
5. 新增 `UserStoreMigrationTests.testSchema4DropsNotesAndPreservesEveryOtherTableAndIndex`：冻结 main 的 schema4，向9张表分别写数据，包含 notes；升级后确认版本5、9→8表、notes及索引不存在、不可查询；其余8表逐行及全部剩余 schema/index SQL 完全一致；二进制书签含 NUL/非UTF8字节，以 hex 精确比较；integrity_check=ok；再次打开仍保留数据。
6. 新增 `UserStoreMigrationTests.testNewAndReopenedStoreHasExactlyEightTablesWithoutNotes`：新建与重复打开精确8表、schema5、integrity_check=ok。

第6条与布局新增：`PlayerPreferenceTests` 覆盖四态顺序/英中映射/每态重开、旧四键隔离及非法状态默认、1/3默认与1/4–1/2夹取/持久化/非有限值回退。`TranscriptTextTests` 四项覆盖 It's/a 等精确逐词点击与空白、英文跨行拖选/高亮重绘保选区/原生复制、中文反向拖选与点击跳播、NSWindow 原生 mouseDown/dragged/up 事件及1pt拖动不查词。

证据：`build/QA/MacPlayerLayout/mac-baseline.log`、`mac-tests-final.log`。最终 `swift test` 退出0，21+92=113，0 failures。原有系统 contacts 服务诊断在基线与最终日志均出现（contactsd.persistence 各5处），不是 XCTest 断言失败；未为此改系统服务或业务代码。

## 真实环境验证与正式产物

- **Mac Release clean build 通过**：`Tools/build_app.sh Release`，`build/QA/MacPlayerLayout/mac-release-clean-build.log`。替换前通过标准 quit 正常退出本项目旧构建。固定身份 R2-Tools Dev / SHA-1 `0EEE41C8B2328176C2A3AE2A1E805F97BD274857` 构建阶段签名，脚本严格核对证书，无 ad-hoc 回退；最终又做 codesign strict/deep 校验，通过。签名证据 `signing-info.txt`，Hardened Runtime 保留。
- **唯一正式 bundle**：`build/Lingoholism.app`。脚本清除 Mac 中间 App；审计并删除本轮 unsigned iOS generic bundle 及两份归属明确的旧 iOS 中间 bundle（其中一份仅含与源文件 hash 一致的词典资源）。历史 `build/QA/` 产物保留。扫描 build 与 .build 后，QA以外仅有上述正式 App。`artifact-audit.json` / `ios-build-artifacts-before-cleanup.json` 留证。
- **iOS generic device clean build 通过**：`xcodebuild -project Lingoholism.xcodeproj -scheme LingoholismiOS -configuration Debug -destination 'generic/platform=iOS' -derivedDataPath build/iOSDevice-MacPlayerLayout CODE_SIGNING_ALLOWED=NO ARCHS=arm64 clean build`，退出0 / BUILD SUCCEEDED。日志 `ios-generic-clean-build.log`；产物为 arm64，platform IOS，minos17.0 / SDK27.1，bundle ID正确，无 XCTest 插件。此为未签名编译检查，不代表安装或运行通过；审计后已删除副本。
- `git diff --check` 通过。未碰 `/Applications` 旧 App 或 R2-Tools 目录；未下载 runtime/GB文件、未轮询、未卸载/重置设备。续跑期间没有再检查/恢复 runtime，也没有启动本轮正式 App或手工修改真实用户库。

## 合成验证与实际使用的界限

113项自动化包含临时目录SQLite夹具、模型持久化、真实 AVPlayer 的既有隔离测试、原生 NSTextView 选区/私有命名粘贴板和合成 NSWindow 鼠标事件；不使用真实用户笔记或生产媒体。迁移完整性结论来自上述夹具，不能冒充 iOS 真实容器迁移或真实用户库审计。

本轮没有 GUI 手感验收、真实鼠标拖动体验、全屏操作验收或实际声音听辨；由用户在唯一正式 App 验收。旧遗留项「Mac 主控制行 GUI 未验（F3-6）」因本轮控件整体迁移，由用户对新布局的验收一并覆盖，不宣称已单独验证。

## 合并前必须补齐的欠账

1. **iOS hosted 全量测试**：原78项不能沿用旧绿灯；本轮预计80项须全跑通过。直接受影响的原用例是 `PlayerIntegrationTests.testProgressRestoresWithoutSeekCountingStudyTime`（去笔记后进度/时长）、`IOSFoundationTests.testSchema3MigrationPreservesMacBookmarksAndAddsManagedFilename`（最终schema5），新增上述两项 `UserStoreMigrationTests` 也须在iOS执行。其余原76项仍须跑，尤其 `AppPreferenceTests` 的两组独立字幕偏好与播放开关验证；本轮未编译或执行 iOS hosted 测试 bundle。
2. **同一模拟器覆盖安装审计**：指定 iPhone17Pro / UDID `9CF40240-90B0-47FF-8A9A-AF778E8DB823`。先按最终源码构建普通 App并审计签名/无测试插件，再覆盖安装，核对安装二进制hash、容器位置与安装前后数据。不得卸载或清数据；本轮未安装、未读取该容器。
3. **iOS 真实库9→8迁移实测**：正常启动升级App触发schema5，确认notes及索引删除、已有笔记清除、恰好8表；其余8表按行数/摘要核对，允许正常启动自身业务产生的变化须逐项解释。补齐四字幕偏好仍原值、进度/学习时长/词汇/复习/AI缓存/本地媒体及书签完好证据，不把Mac夹具结果替代此项。

## 开发过程错误与修正

- 先加状态/持久化测试，旧AppModel缺新接口编译红；迁移测试在旧schema4真实运行，确认notes未删除、9表与版本4等断言红，再实现schema5。
- 原生文本初版nil container会选择TextKit2，layoutManager为空，新增测试抓到后改为显式TextKit1栈；CGFloat最大值歧义补显式类型。
- 复制测试最初传现代字符串type，NSTextView声明的实际可写type为NSStringPboardType，导致测试写入失败。按原生Copy入口改用 writablePasteboardTypes，仍断言写入成功与复制文本逐字一致，使用独立命名粘贴板，不改用户剪贴板。
- 增加1pt原生drag事件后复现错误进入查词；改为收到dragged事件即判选择，补回归并再次全量113/113、重做最终Release clean build。未删除失败日志或削弱断言。
- 迁移夹具比较schema时需排除所有tbl_name=notes的对象，包含自动主键索引；其余对象仍全量精确比较，书签再以hex补强。

初次开工曾按原环境预算闸中止，记录在 agent.md。用户随后明确采用路径B，本轮已完成上述开发及调整后的验证，后续等待用户验收，不自行提交或合并。


## 修复轮 1

日期：2026-10-23。按用户实测反馈完成 F1–F6；本节覆盖前文中与之冲突的规格，尤其工具栏横贯与列表字幕跟随循环状态的旧口径作废。仍在 `codex/mac-player-layout` / HEAD `302c3a932270c93e7afd5601130fd9b9fba78177`，本分支开发及本轮修复均未提交、推送、合并或建 PR。

### F1–F6 实现与验证

| 编号 | 实现文件 / 位置 | 验证结果与界限 |
| --- | --- | --- |
| F1 | `Sources/LingoholismMac/PlayerPage.swift` / `PlayerPage`：左右 HStack 内，左列 VStack 包含主区与底部 PlaybackControls；右列与分隔线占内容区全高。工具栏只在左列，视频/音频共用结构。 | 新增原生 NSHostingView 布局测试，两种播放页均确认右栏原生滚动区延伸到650pt高窗口的620pt以下；视频页还确认右栏底部比视频面板底部低至少50pt，覆盖工具栏不再挤占右栏的回归。GUI手感待用户验收。 |
| F2 | `PlayerPage.swift` / `TranscriptView` 移除 model.english/chinese 条件，左右语言有内容就固定显示；`SubtitleOverlay` 仍读四态。`SettingsView.swift` 说明改为“仅控制播放器当前句；默认双语，右侧逐句列表始终双语”；`PlayerPreferences.swift` 同步按钮 AX/tooltip 的播放器口径。 | 关闭播放器字幕时，原生视图树中仍同时存在英文、中文 NSTextView，视频/音频均通过；原3项字幕顺序/持久化/旧键隔离测试完整保留。播放器仍使用原 mac.subtitle.mode 与同窗口全屏状态。 |
| F3 | `PlayerPage.swift` / 固定命名坐标 `player-split`、`splitDrag`/`draggedFraction`；`PlayerPreferences.swift` / `PlayerSplitDrag` 冻结起始宽度/比例/指针位置。松手用同一公式保存一次，再清预览；离页取消预览。 | 新增2项确定性测试，覆盖全区间单调、边界夹取、每点分隔位置、反向逐点一致、3pt按下偏移、往返无漂移、拖动中未写库、松手落点精确持久化与重开恢复。实际序列日志/JSON及根因详见下节；真实鼠标手感待用户终验。 |
| F4 | `RootWindowView.swift` / 全局 sidebar：展开212pt、折叠64pt（原有token）。折叠只显示图标，每个导航项 `.help(route.title)`，保留选中、hover、键盘focus-visible及AX名称；底部信息改图标/tooltip。**切换入口位于现有全局顶部工具栏最左侧，使用 macOS sidebar.left 图标**，tooltip/AX分别为“收起侧栏”或“展开侧栏”。`AppModel.swift` / sidebarCollapsed、toggleSidebar，用 UserDefaults 的 `mac.sidebar.collapsed` 保存窗口外壳偏好。 | 新增隔离 UserDefaults suite 测试：默认展开、切换后遍历全部Route状态不变、新建AppModel恢复折叠、再次展开后重建仍展开。没有改共享UserStore或iOS偏好；真实App重启/图标tooltip显示待用户GUI验收。 |
| F5 | `AppModel.swift` / `enterPlayer`：页面task调用同一入口，加载后观察AVPlayerItem.status，readyToPlay才调用既有play；错误/取消/离开路由/换媒体时不启动，后续手动播放版本及查词暂停优先。使用有缓冲AsyncStream保存就绪事件，退出即撤销KVO并finish。原句请求优先调用既有playSentence，不再普通自动播放覆盖它。openContent移入AppModel以集中清除过期原句请求，replay在打开后设置原句；`PlayerPage.swift` / task与重试入口接入。 | 新增4项AVPlayer集成测试：两个页面路由从真实存储的3000ms进度自动播放；查词暂停/恢复一次及已打开词卡不被自动播放越过；缺书签与损坏媒体错误态/不在播；离页与取消不启动；原句4000–4400ms优先并到点暂停。使用隔离静音PCM和真实AVPlayer，两路由均测，不冒充真实视频解码或真实R2流媒体验收。 |
| F6 | `RootWindowView.swift` / `AppBrandIcon`：直接读取与App图标同一份 `Resources/Lingoholism.icns`（正式构建从Bundle，QA从仓库），不再绘制蓝色L方块；展开保留Lingoholism名称，折叠只留图标。 | 新增测试确认实际资源逐字节等于仓库icns且可被NSImage打开；正式bundle的CFBundleIconFile正确，打包icns的SHA256与仓库完全一致。视觉大小/布局待用户终验。 |

### F3 根因、修法与确定性证据

源码定位的主因是原 `DragGesture(minimumDistance:0)` 使用默认 **local坐标**，附着点正是移动中的分隔线。布局根据translation移动分隔线后，下一次local位置相对于新分隔线重新计算，当前布局又反过来进入位移计算，形成往复反馈。旧代码用 `@GestureState` 临时位移与旧持久化比例合成布局，结束时自动复位与保存的顺序也不宜作为稳定落点的依据。

GeometryReader在原左右分栏结构中测量的是外层总宽度；并非右栏一变宽，外层总宽度必然改变。旧代码也已经只在onEnded保存，**不是拖动中反复写SQLite**。本轮同时固定坐标系与拖动基准，避免将疑似原因直接当作事实。

修后以整个播放器内容区HStack的命名坐标为基准，一次拖动捕获 `W=内容宽度−8pt分隔区`、`f0=起始右栏比例`、`x0=按下时指针X`，后续只计算：

`fraction = clamp(f0 − (x − x0) / W, 1/4, 1/2)`

预览只写SwiftUI局部State，不写偏好；松手用同一捕获对象计算最终fraction，先保存一次、再清预览。指针按在8pt命中区的任意位置时保留按下偏移；除触及上下限外，分隔线按相同位移一比一跟随，既不换基准也不累计增量误差。`clampedTranscriptFraction` 仅标为 nonisolated 纯计算，规则不变。

`PlayerLayoutFixTests.testSplitDragIsMonotonicInStableCoordinatesAcrossBothLimits` 实际输出（W=900，f0=1/3，x0=600）：

| 指针X | fraction | 分隔边界X |
| --- | --- | --- |
| 720（越界） | 0.250000 | 675 |
| 670 | 0.255556 | 670 |
| 600 | 0.333333 | 600 |
| 540 | 0.400000 | 540 |
| 450 | 0.500000 | 450 |
| 420（越界） | 0.500000 | 450 |

完整31点从720到420、步长−10，断言fraction单调不减，区间内每点边界等于指针X，反向顺序逐点精确相等。第二项 `testSplitDragPreservesGrabOffsetAndPersistsExactRelease` 以3pt按下偏移多次往返，拖动中键仍未创建；松手位移−47pt对应fraction约0.385555556，SQLite字符串回读/新模型恢复与松手double完全相等。

证据：`build/QA/MacPlayerLayout/Fix1/mac-tests-final.log` 中 `F3 drag sequence` 行，以及从该实际日志提取的 `divider-drag-sequence.json`。这证明所用计算/持久化链的确定性；没有把合成序列当成真实鼠标手感或录屏终验。

### 自动化计数与新增项

本轮先重跑基线 **113/113 = MacLookup21 + Core92**，最终 **122/122 = MacLookup30 + Core92，0 failures**。新增9项，删除0项；前轮113项与断言全部保留，iOS/核心既有测试未改。

`Tests/MacLookupTests/PlayerLayoutFixTests.swift` 新增5项：

1. `testSplitDragIsMonotonicInStableCoordinatesAcrossBothLimits`：F3全范围/正反序列与边界位置。
2. `testSplitDragPreservesGrabOffsetAndPersistsExactRelease`：F3按下偏移、无中途落盘、松手精确持久化。
3. `testSidebarCollapsePersistsAcrossRoutesAndReopening`：F4全局状态与隔离偏好重建。
4. `testSidebarBrandUsesRepositoryAppIcon`：F6正式资源等同与可解码。
5. `testTranscriptStaysBilingualWithPlayerCaptionsOffAndExtendsBelowVideo`：F1/F2两页面原生布局与固定双语。

`Tests/MacLookupTests/MacAutoplayTests.swift` 新增4项：

6. `testBothPlayerRoutesAutoplaySavedProgressAndKeepLookupPauseResume`：F5两个路由/保存进度/真实AVPlayer rate、查词暂停恢复及已打开词卡保护。
7. `testLoadFailureNeverAutoplaysOrClaimsPlaying`：F5缺书签、损坏资源错误态。
8. `testEntryCannotAutoplayAfterLeavingPageOrTaskCancellation`：F5离页与取消任务。
9. `testOriginalSentenceOverridesNormalAutoplayAndStillStopsAtSentenceEnd`：F5原句优先与到点停止。

日志：`Fix1/mac-baseline.log`、`mac-tests-final.log`；红灯和开发中日志保留，没有删除失败证据或为通过而放宽断言。

### 构建、真实环境与合成验证

- `Tools/build_app.sh Release` **clean build通过**；日志 `Fix1/mac-release-clean-build.log`。正常quit本项目运行中的旧构建后替换，固定证书SHA-1 `0EEE41C8B2328176C2A3AE2A1E805F97BD274857`，构建阶段签名和指纹校验通过；最终再次 `codesign --verify --deep --strict` 成功。未改身份/权限/证书信任或Keychain ACL。
- 正式产物仅 `build/Lingoholism.app`；扫描 `build/` 和 `.build/`，QA以外没有其他App。历史QA目录不清除。`Fix1/artifact-audit.json`、`signing-info.txt` 保存二进制/图标hash、固定身份和唯一入口证据。没有启动新正式App做GUI验收。
- 开始修复时保存40个iOS/核心源码及iOS测试文件hash；交付时逐一完全相同。`untouched-source-baseline.json` / `untouched-source-verification.json` 留证。本轮只增加Mac代码/测试，不把前轮尚未提交的iOS差异误报为本轮新改动。没有iOS build、hosted测试或模拟器/runtime检查与恢复尝试。
- 测试中的布局是隔离模型+原生NSHostingView/NSWindow视图树；自动播放是临时PCM与真实AVPlayer；F3是确定性计算/偏好回读。未读取或手工修改用户数据库/原媒体，不读取真实R2凭据。真实GUI拖动、侧栏切换/tooltip、正式图标观感、App重启持久化、真实视频/R2入页播放与全屏/声音手感留给用户验收。
- `git diff --check`通过。未动 `/Applications` 旧App或R2-Tools目录，无下载、设备重置/卸载、轮询救环境。

### 开发中发现的问题与修正

- 新测试先因缺少拖动状态/侧栏偏好/图标入口/入页方法编译红，再实现对应接口。纯夹取函数最初受AppModel主actor隔离，改为nonisolated纯函数后编译通过，计算规则未变。
- 自动播放首版使用Combine的AsyncPublisher桥接就绪事件，测试出现已加载却等待超时；改为KVO向bufferingNewest(1) AsyncStream发送状态，避免消费者切换迭代时丢失就绪事件，退出时解除观察。
- 补“已有查词卡打开时再进入”断言后，两个路由均复现自动播放越过查词暂停；在就绪分支尊重lookup暂停状态与手动播放版本，再全量122/122通过。没有修改既有LookupPlaybackSession或播放核心。

### 未验证与合并前门槛

用户终验本轮F1–F6真实GUI，尤其F3连续拖动手感。旧「Mac主控制行GUI未验（F3-6）」继续由本轮新布局的用户验收一并覆盖，不宣称单独验证。

iOS欠账不变：合并前必须跑hosted全量（预计80=原78+前轮迁移2）、同一iPhone17Pro覆盖安装及数据/二进制审计、真实iOS库9→8迁移与四字幕偏好复核。本轮没有新增任何iOS通过结论。


## 修复轮 2

日期：2026-10-23。继续 `codex/mac-player-layout`，HEAD=`302c3a932270c93e7afd5601130fd9b9fba78177`。本轮及前轮代码均未提交；没有提交、推送、合并或建 PR。**G1–G4代码与自动化完成，GUI待用户终验；G5代码已接入，但授权与严格静默读取未通过，不能算全部五项验收完成。** 用户回复“暂时无法操作”后，没有再次调用允许认证 UI 的入口。

### G1–G5 实现与结果

| 编号 | 实现文件 / 位置 | 验证结果与界限 |
| --- | --- | --- |
| G1 | `Sources/LingoholismMac/PlayerPage.swift` / `PlaybackControls`：上行14pt小字时间与mini进度线，下行28pt单行小图标；播放最左，其后上一句/下一句、原速率菜单、字幕循环、音量弹出滑杆，全屏最右。`PlayerPreferences.swift` / `SubtitleModeButton(compact:)` 提供28pt紧凑形态。外层仍在左播放器列，横向12pt、纵向8pt内边距，工具栏内容46pt、含内边距约62pt。 | 新测试以360pt宽的原生NSHostingView测内容高度≤48pt且宽度不溢出；原F1/F2两页面布局测试、播放/速度/查词回归全绿。沿用现有主题token，无新增功能或颜色。实际密度、音量弹层及全屏手感待用户验收。 |
| G2 | `RootWindowView.swift` / 外壳HStack中侧栏后的分隔线：仅折叠时在竖线顶部留出既有 `LingoLayout.toolbarHeight`=64pt透明区，竖线从内容分隔位置开始；展开时仍为原全高线。 | 成因是RootWindowView忽略顶部safe area，全高Rectangle一起画入隐藏标题栏/红绿灯区域，64pt折叠栏边界显得突兀。改动只控制折叠态线的起点，现有侧栏展开/持久化测试保留通过。真实红绿灯对齐观感未做GUI验收。 |
| G3 | `WordPopover.swift` / `SubtitleWord`：播放器叠层禁用原生focus effect，选中/悬停也不再给词面蓝底或蓝字；保留按钮、焦点、词卡与既有lookup会话。`PlayerPage.swift` / `TranscriptView`：标题固定32pt；列表改为ScrollView+LazyVStack，句跳由行背景接收。`TranscriptText.swift` / `TranscriptTextView`：明确接受首击、禁止鼠标手势拖动窗口，原生文本独占click/drag判定。 | 完整TranscriptView+NSWindow托管测试先复现选区松手归零，固定标题后英/中分别选中16/7字符，原生选择导出到独立pasteboard与对应子串精确相等。旧4项文本测试、9项查词会话测试完整保留全绿。没有把合成事件当作用户真实拖选或Cmd+C终验；根因与证据见下。 |
| G4 | `PlayerPage.swift` / `TranscriptFollowMotion`、`TranscriptView.onReceive` 与 `TranscriptCueBackground`：正在播放且相邻下一句时，scrollTo使用0.25秒easeInOut；高亮也以0.25秒easeInOut切换。首次/切媒体/非相邻跳转/暂停定位直接滚到目标；短暂nil字幕间隙保留前一句索引。 | 新测试确认仅在播相邻索引启用动画，首次/空索引/前后跳转/暂停不启用，固定时长0.25秒。手动滚轮或选字仍停止跟随，“回到当前句”恢复；自动跟随偏好保留。连续播放的平滑度、无闪烁与长列表实际表现待用户终验。 |
| G5 | 新 `Sources/LingoholismMac/MacKeychainStore.swift`、`Sources/MacKeychainService/main.swift`、`Resources/MacKeychainService-Info.plist` / entitlements；`Tools/build_app.sh` / 稳定内嵌服务构建、`Tools/generate_project.py` / Mac专属嵌入阶段。Mac的AppModel、ContentModel、PlaybackCoordinator、WordLookupModel改走同一存取服务；设置页新增显式授权入口；`LingoholismApp.swift`提供仅输出状态的审计入口。 | 固定证书/双向签名约束、真实XPC调用、服务跨不同App构建的二进制稳定性已验证。**严格禁止UI查询仍失败：正式A与不同构建B均-25293；凭据是否存在在失败结果中为null，不推断为不存在。授权迁移未完成，G5尚未达到用户指定验收标准。** |

### G3 拖选失败的根因与修法

之前只对独立NSTextView合成pointerDown/Dragged/Up，漏掉了宿主布局在手势中发生变化。完整列表里第一次拖动会调用selectionStarted，将following从true改为false，标题中出现带内边距的“回到当前句”按钮，使标题高出13pt，正文整体下移。鼠标的窗口坐标未变，换算到文本局部坐标却从y=9变成y=-4；原生插入位置因此回到0，松手又计算一次后原有16字符选择被清空。中文第二次拖动可能正常，因为标题已经增高，解释了单独原生组件测试不能覆盖真实缺陷。

`Fix2/drag-diagnostic.log` 记录旧路径：英文down `(1,9)`，drag `(121.179,9)` 得16；up换算后 `(121.179,-4)` 得0。修为标题始终32pt后，新增托管回归断言文字在整个手势中的窗口Y不变；日志 `mac-tests-delivery.log` 输出英文 `{0,16}`、中文 `{0,7}`。测试使用完整TranscriptView视图树实际hitTest命中的NSTextView，投递原生dragged/up事件，再向命中对象派发down；无拖动单击仍走原lookup，中文/空白走句跳，拖动不触发查词/句跳。复制验证调用NSTextView的原生选择写出链，使用独立pasteboard，不覆盖用户剪贴板。

开发中曾怀疑List拦截事件，但最早的hitTest使用了错误坐标空间；纠正为父视图坐标后，命中确实是文本。**不能将List拦截当作已证实根因**。最终保留ScrollView+LazyVStack以统一滚动动画与行背景句跳职责；真正复现并修正的是标题重排。英文/中文真实鼠标拖选高亮与Cmd+C、播放器去蓝框及查词暂停/恢复，仍以用户终验为准。

### G5 钥匙串定位、修法与逐项状态

实际只有一个密码条目：service=`com.slade2.lingoholism.mac.v1`，account=`service-keys`，内部JSON同时保存R2 Access Key ID、R2 Secret Access Key、DeepSeek API Key。不是三个独立条目。只读ACL元数据成功；前后均为15个trusted apps与10个历史 `cdhash:` 分区，未写ACL、未删除或重建该条目。固定证书为自签R2-Tools Dev，无TeamIdentifier；本轮App/服务CDHash不在旧分区中。

定位到跨构建授权不稳定的机制：普通trusted-application ACL和partition list是两道检查；自签代码的partition由CDHash构成，固定证书并不能使重编后的CDHash保持不变。因此只补一个证书DR不足以保证跨构建。依据：[Apple Security的partitionIdForProcess实现](https://github.com/apple-oss-distributions/Security/blob/main/securityd/src/clientid.cpp)、[Apple DTS关于ACL与partition独立检查的说明](https://developer.apple.com/forums/thread/845980)、[Apple ACL文档](https://developer.apple.com/documentation/security/access-control-lists)。这些机制与实际历史CDHash列表相符；没有宣称已经逐次重现用户所有日常启动弹窗。

本轮将钥匙串读写放到窄接口内嵌XPC服务，由它持有稳定的代码身份。App与服务互相检查“精确bundle identifier + 固定证书leaf SHA-1”，服务保持sandbox与hardened runtime，没有网络权限，只处理原service/account。`JoinExistingSession=true`使服务使用调用App的登录audit session（本机 `man xpcservice.plist` 对该键有明确定义）。现有密码仍留在原Keychain条目，原ACL/设备保护不改，不写文件或UserDefaults；读出的数据仅在认证XPC和App内存中使用。原Core KeychainStore和iOS调用不改。

服务只在自己的源文件、Info/entitlements或Swift编译器版本变化时重新生成，其他App代码重编复用签名服务；每次构建严格校验服务身份。`build/KeychainService.xpc`是该独立组件缓存，不是额外App。以后若服务自身或工具链更新、缓存被清除导致服务身份变化，可能仍需再次授权，不能承诺任何未来升级永远免授权。

普通启动/read/write显式禁止交互；只有用户主动点设置页“授权钥匙串访问”时，服务临时允许交互、完成后恢复禁止，读写由锁串行以免互相改变进程交互状态。最初审计仅设 `kSecUseAuthenticationUIFail`：旧式文件Keychain shim未能提供足够严格的禁UI保证，主App一次查询延迟约35秒后返回0/三个字段存在，这份结果**不计作严格静默通过**。最终加 `SecKeychainSetUserInteractionAllowed(false)`，检查设置返回值，同时保留查询UI flag；诊断进程使用后恢复原值，服务默认始终禁止。依据：[Apple旧式交互开关](https://developer.apple.com/documentation/security/seckeychainsetuserinteractionallowed(_:))、[Apple开源实现](https://github.com/apple-oss-distributions/Security/blob/main/OSX/libsecurity_keychain/lib/SecKeychain.cpp)。

| 原条目内的密钥 | 初步查询 / 授权前 | 最终严格禁止UI，正式A | 不同App构建B | 结论 |
| --- | --- | --- | --- | --- |
| R2 Access Key ID | 初版XPC -25308；旧主App非严格查询返回存在 | -25293，存在性未知 | -25293，存在性未知 | 尚未静默读取成功 |
| R2 Secret Access Key | 同一条目、同上 | -25293，存在性未知 | -25293，存在性未知 | 尚未静默读取成功 |
| DeepSeek API Key | 同一条目、同上 | -25293，存在性未知 | -25293，存在性未知 | 尚未静默读取成功 |

严格legacy-direct诊断同为-25293。日志只保存OSStatus和存在布尔/null，从未输出密码或密钥内容。初版显式授权调用返回-25308，没有取得“始终允许”完成证据；用户随后回复“暂时无法操作”，本轮此后不再发起授权。最终待补步骤：用户方便时从设置入口完成系统授权；然后正式App禁止UI查询须返回0且三个已配置字段均存在，退出重开与不同App构建再次查询也须返回0，才可将G5改为通过。若设置入口仍不能带出可授权的系统UI，需继续定位，不能将本次-25308/-25293解释为已完成迁移。

跨构建身份实际证据：A版本1，App CDHash `9bfd03dbedd894ec9c96637e52d90b3fa771a16d`；B以 `CURRENT_PROJECT_VERSION=2` 重编，App CDHash `6a9b11e193cf8e4cc3bca19649a78ecbc93a6656`。两者服务CDHash均 `6c1e342d5c56a396f9d6686d78a449d23edbbfbb`，服务可执行文件SHA256均 `2d0f8d0ba72f7045bfacc7a5a9b501156eb5d0239b3e53d88b3a4445478b92a6`。A/B均通过strict/deep；B仅用于审计，已删除其中间App，正式交付仍为A。身份稳定证明不等于授权后读取证明。

### 自动化计数与新增项

本轮基线 **122/122=MacLookup30+Core92**；最终精确代码 **126/126=MacLookup34+Core92，0 failures**，新增4、删除0，原122项及断言完整保留，未修改Core/iOS测试。新增均在 `Tests/MacLookupTests/PlayerFix2Tests.swift`：

1. `testControlsFitCompactHeightAtNarrowPlayerWidth`：G1紧凑内容尺寸。
2. `testFollowAnimationOnlyAppliesToSequentialPlayback`：G4相邻在播策略与0.25秒时长。
3. `testHostedTranscriptReceivesRealHitTestingAndMouseDrag`：G3完整宿主命中、手势中布局不位移、英中选择与正确文本导出。
4. `testKeychainServiceRequirementPinsExactCertificateAndIdentifier`：G5代码签名requirement可解析且固定到正确identifier/证书；不冒充真实密码读取通过。

证据 `build/QA/MacPlayerLayout/Fix2/`：`mac-baseline.log`、`mac-tests-delivery.log`。保留开发中的红灯、误坐标测试与诊断日志。一次全量在未修改的 `ProgressiveMediaTests.testCancellationAndMediaReplacementStopPendingFragments` 释放AVURLAsset时挂起，sample显示AVFoundation/CoreMedia线程互相等待（`core-test-sample.txt`），停止该进程后一次完整重跑126通过；补严格禁UI后最终完整重跑仍126通过。没有绕过该用例或放宽断言。contactsd系统日志与既往相同，未改系统服务。

### 构建、真实环境与合成验证

- 最终 `Tools/build_app.sh Release` clean build成功，日志 `mac-release-strict-ui.log`；固定签名SHA-1 `0EEE41C8B2328176C2A3AE2A1E805F97BD274857`，App与内嵌服务strict/deep校验通过，证书指纹校验通过。最后又做版本2交叉build成功，未替换正式版本1。
- 最终扫描build/.build中QA以外仅 `build/Lingoholism.app`；`artifact-audit.json` / `signing-info.txt`保存最终签名和hash。历史QA保留，未触碰 `/Applications` 旧App与R2-Tools。
- 真实环境验证：固定签名构建、真实XPC往返、实际Keychain元数据与严格无UI读取失败状态、不同App构建服务身份一致。没有运行网络连接测试、输出密钥或改写用户数据库。未以正式App做GUI操作验收。
- 合成/隔离验证：NSHostingView/NSWindow布局与合成鼠标事件、独立pasteboard文本导出、滚动策略计算、真实AVPlayer+临时静音PCM回归。这些不能替代用户的拖选复制、蓝框、红绿灯对齐和连续播放滚动验收。
- 本轮开始时18个iOS源码/测试hash全部不变；另与修复轮1开始的40个Core/iOS源码和iOS测试hash核对，也全部不变。见 `ios-source-verification.json` / `core-ios-source-verification.json`。本轮没有iOS构建、测试、模拟器/runtime检查恢复或下载。`git diff --check`通过。

### 未验证与合并前欠账

G1–G4真实GUI待用户终验，G3以真实鼠标拖选和Cmd+C结果为准。G5待用户一次系统授权后再做严格静默读取、重启与跨构建成功验证，当前未通过。旧「Mac主控制行GUI未验（F3-6）」因控件整体迁移，仍由用户对新布局的验收一并覆盖，不宣称已单独验证。

iOS合并前门槛保持：hosted全量预计80（原78+迁移2；受影响的原笔记混合测试调整及schema测试见开发轮明细）、同一iPhone17Pro覆盖安装/数据与二进制审计、真实iOS库9→8迁移实测和四字幕偏好复核。本轮没有新增iOS通过结论。所有改动停留本分支未提交，等待用户验收与明确收尾指令。


## 修复轮 3

日期：2026-10-23。仍在 `codex/mac-player-layout` / HEAD `302c3a932270c93e7afd5601130fd9b9fba78177`，本轮和前轮改动全部未提交，没有提交、推送、合并或PR。Mac基线126/126，最终130/130。

### H1–H5 实现、验证与限制

| 编号 | 实现位置与行为 | 验证结果 / 未验证项 |
| --- | --- | --- |
| H1 | `Sources/LingoholismMac/WordPopover.swift` / `WordPopover`关闭X：加 `.focusEffectDisabled()`，保留focusable、closeFocused及打开后的焦点交接。两处点词弹窗共用该组件。蓝框来自弹窗task主动将键盘焦点放到关闭按钮后的系统focus effect。 | 原查词/关闭/暂停恢复/焦点会话测试全保留通过；关闭action未改。打开与点按后蓝框的真实视觉终验仍由用户完成；不移除键盘或无障碍焦点来掩盖问题。 |
| H2 | `SettingsView.swift` 删除整个“钥匙串访问”区块及按钮。`MacKeychainStore.swift` / `load`、新增 `MacKeychainReadSession`：正式App读取先严格静默查询，只有授权相关错误（-25293/-25308/interactionRequired）才允许系统UI重试一次；进程共享锁串行并发调用，每次启动最多一次授权机会，取消后本次启动不重复弹；已授权时只做静默读取。错误说明不再指向设置入口。`LingoholismApp.swift` 移除允许UI的命令行授权入口，审计只能禁止UI。 | 新2项测试覆盖先静默后一次授权、拒绝后不重复、授权成功后静默、已可读/不存在/服务不可用不误弹。QA编译显式禁授权，不读取真实密钥完成这些策略测试。真实禁止UI复验本轮已成功：正式A、新进程A、不同构建B均status0且三个字段存在。真实首次系统弹窗流程未触发，不为验证重新撤销授权或反复弹窗。详见下节。 |
| H3 | `DesignTokens.swift` / `LingoLayout.sidebarCompact` 从实际代码64pt改为70pt（用户以65pt描述，最终值严格为70）。`RootWindowView.swift` / sidebar后的分隔线恢复原全高1pt Rectangle，移除G2的64pt透明顶部。 | 新测试断言70pt，原跨页面折叠/持久化测试全保留。几何结果：侧栏右边界到x=70，1pt线完整延伸到标题栏顶边，内容从x=71开始；图4中折线缺口已从结构上取消。红绿灯本身由系统布局，未改窗口按钮；与绿灯的实际间距/视觉对齐未截图测量，留用户终验，不宣称真实观感已验。展开态宽度与原全高线不变。 |
| H4 | `AppModel.swift` / `playerOrigin`、`openContent`、`returnFromPlayer`：从非播放器页面进入时保存来时Route，播放页内换媒体保留原目标；返回时关闭词卡且不恢复播放、取消原句、暂停，再恢复原Route。`PlayerPage.swift` / 左播放器列标题前增加28pt `chevron.backward` 原生plain按钮，含返回tooltip/AX，两类页面共用。 | 新测试覆盖home/library/podcasts/vocabulary来源×视频/音频，两次打开不覆盖来源，返回后路由/当前媒体保留、不在播、无词卡。页面仍按既有Route导航重建规则，未添加新的页面状态机制。真实按钮点击与返回页滚动/筛选表现待用户验收。 |
| H5 | `PlayerPage.swift` / `PlaybackControls`删除音量按钮、popover、Slider及volumePresented状态。Mac源码不再写AVPlayer.volume或isMuted，使用AVPlayer默认volume=1、未静音，输出随系统全局音量。视频/音频共用，无替代App内音量入口。 | 新测试确认播放器默认volume1、isMuted=false；搜索确认Mac播放页无音量按钮/滑杆或volume赋值。原播放/进度/速率/句导航测试全绿。真实系统音量按键与声音听感未验。 |

### H2 当前授权状态与跨构建严格复验

修复轮2历史结果为-25293，本轮当前状态已不同。**本轮只调用严格禁止认证UI的诊断，没有调用允许UI的入口，也没有启动新正式App来触发授权。** 不知道用户何时完成了授权，不能宣称由本轮工具自动完成“始终允许”。当前实际查询已能静默读取，因此无需再要求用户重复授权。

沿用修复轮2同一个稳定签名服务，本轮未改服务源码/Info/entitlements；其SHA256仍为 `2d0f8d0ba72f7045bfacc7a5a9b501156eb5d0239b3e53d88b3a4445478b92a6`、CDHash仍为 `6c1e342d5c56a396f9d6686d78a449d23edbbfbb`。双向精确identifier+固定证书检查、sandbox/hardened runtime与原Keychain条目保持。没有改ACL、转存密钥、索取密码或输出密钥。

三项密钥仍共存于一条service=`com.slade2.lingoholism.mac.v1` / account=`service-keys` JSON密码条目，表中分别报告内部字段的读取结果：

| 密钥字段 | 正式A禁止UI | 新进程A禁止UI | 不同构建B禁止UI |
| --- | --- | --- | --- |
| R2 Access Key ID | status0 / 存在 | status0 / 存在 | status0 / 存在 |
| R2 Secret Access Key | status0 / 存在 | status0 / 存在 | status0 / 存在 |
| DeepSeek API Key | status0 / 存在 | status0 / 存在 | status0 / 存在 |

诊断直接走 `readStatus(false)`，绕过正常读取的首次授权策略；服务同时使用 `SecKeychainSetUserInteractionAllowed(false)` 与 `kSecUseAuthenticationUIFail`。日志仅有OSStatus与存在性布尔，数据仅在Keychain调用/XPC/App内存中使用。证据：`Fix3/keychain-strict-no-ui.json`、`keychain-relaunch-no-ui.json`、`keychain-cross-build-no-ui.json`。

正式A版本1，App CDHash `5b9586c168b4840a8a903f880bab765e17ae9f3a`；同固定证书以CURRENT_PROJECT_VERSION=2重编B，App CDHash `cda199aaa675abe5ef76c49522e9975fec3e030c`。两者服务hash完全一致、内外strict/deep均通过，跨构建B也实际静默读出；`keychain-cross-build-audit.json`保存对照。B已删除，正式交付仍为A。这里的新进程读取证明退出后可再静默读取，不冒充正常GUI启动/系统重启全过程验收。

首次尚未授权时的真实系统弹窗、取消与“始终允许”按钮交互，本轮未执行；当前已授权，未清授权来造复现。以后服务自身或工具链变动可能改变服务身份，需要再次系统授权，这一修复轮2限制保留。

### 自动化计数、构建与验证分界

- 基线 `swift test` **126/126=MacLookup34+Core92**；最终 **130/130=MacLookup38+Core92**。原126项和断言全部保留，新增4、删除0，无Core/iOS测试修改。新增文件 `Tests/MacLookupTests/PlayerFix3Tests.swift`：`testFirstReadRequestsAuthorizationOnlyOnceAfterSilentFailure`、`testAuthorizedReadsAndMissingItemsNeverRequestUI`、`testBothPlayersReturnToOriginalRouteAndKeepPageState`、`testCollapsedWidthAndPlayerUseSystemVolumeWithoutAttenuation`。日志 `Fix3/mac-baseline.log`、`mac-tests-final.log`，本轮测试无失败。
- `Tools/build_app.sh Release` **clean build通过**，固定R2-Tools Dev证书SHA-1 `0EEE41C8B2328176C2A3AE2A1E805F97BD274857`，签名/指纹校验及最终strict/deep通过。首次脚本因本项目旧App正在运行按保护规则退出；正常quit该精确路径App后再构建成功，未强杀或绕过替换保护。日志 `mac-release-running-app-guard.log`、`mac-release-clean-build.log`。版本2交叉build成功另记 `mac-cross-build.log`。
- 正式构建扫描build/.build的QA以外仅 `build/Lingoholism.app`，B中间App已删除；签名与唯一产物见 `artifact-audit.json` / `signing-info.txt`。不碰 `/Applications` 旧App与R2-Tools，无下载、模拟器runtime恢复或iOS构建。
- 40个Core/iOS源码及iOS测试文件与本轮开始hash完全一致，见 `untouched-before.json` / `untouched-verification.json`。`git diff --check`通过。
- 真实环境已验证：固定签名构建、真实Keychain禁止UI读取、新诊断进程读取、不同签名App代码构建仍可读取。合成/隔离验证：授权策略以注入返回值测试；导航/AVPlayer默认值/既有宿主选择复制等自动化。真实GUI焦点框、70pt与红绿灯观感、返回按钮、系统音量听感均待用户终验。

旧「Mac主控制行GUI未验（F3-6）」随新布局由用户验收，不宣称已单独验证。iOS欠账仍为合并前门槛：hosted预计80（原78+迁移2）、同一模拟器覆盖安装/数据与二进制审计、真实iOS库9→8迁移及四字幕偏好复核，本轮均未执行。全部工作停留本分支未提交，等待用户验收与明确收尾指令。


## 修复轮 4

日期：2026-10-23。仅处理J1/J2，仍在 `codex/mac-player-layout`，HEAD=`302c3a932270c93e7afd5601130fd9b9fba78177`，本轮与此前代码全部未提交；没有提交、推送、合并或PR。Mac基线130/130，最终134/134。

### J1 当前句进度填充

实现：`Sources/LingoholismMac/PlayerPage.swift` / `TranscriptCueBackground`，新 `Sources/LingoholismMac/PlayerPresentation.swift` / `PlayerSubtitleFrame.progress`、`TranscriptProgressFill`、`TranscriptFillView`。

当前行按同一播放位置选择字幕，填充比例为 `clamp((position*1000-startMs)/(endMs-startMs),0,1)`。未填充部分和非当前行均沿用较浅的 `LingoColors.surfaceSubtle`；已填部分用原浅蓝token `LingoColors.brandSoft`，外沿按原行圆角裁切，不新增颜色。到本句开始比例为0，到本句结束为1，进入下一句重新从0起；seek到句中按新位置直接重算。

复用现有PlaybackClock约200ms发布的position/playing/buffering，及既有播放rate，不添加Timer、TimelineView或display link。系统Core Animation按线性曲线，将本次权威位置对应的宽度插值到满宽，持续时间为 `(endMs/1000-position)/rate`；下一次时钟更新即按实际位置校正。暂停/缓冲时删除动画、固定为当前position对应的宽度，恢复/变速后重新计算剩余时间。每句到点的模型目标就是满宽，不使用固定0.2秒滞后的补间。

G4的0.25秒easeInOut自动跟随、手动滚动暂停跟随和回当前句逻辑均未改。填充层只观察时钟，列表本体不加入高频观察；原生视图hitTest返回nil，不占用查词/拖选/句跳。滚动只改变行origin时不重启动填充，只有尺寸改变才重排图层，避免滚动动画与填充反复互相重置。原整行高亮色的淡入淡出由进度填充替代，滚动过渡独立保留。

验证：新增比例计算与原生CALayer测试，检查0/25%/50%/100%、前后越界夹取、倒退seek重算；200pt行从50pt线性填至200pt且duration=0.45秒，暂停固定80pt且无动画，seek后从20pt重新动画、下一句从0、结束满200pt。原G4策略测试、完整列表拖选/复制与查词/播放回归全部通过。实际视频连续填充、暂停/seek和滚动观感未做GUI验收，模型/图层断言不能代替实际逐帧显示验收。

### J2 中英字幕配对渲染与根因

接受用户已逐条核对的事实：真实S01E01两份SRT各669条、起止毫秒完全一致。本轮没有向文件偏移方向排查，也未改字幕文件或核心解析/合并算法。

定位层是Mac `SubtitleOverlay.body`：旧英文读取 `clock.cueIndex` 对应的 `coordinator.cues[index].english`；旧中文用 `clock.position` 在 `coordinator.chineseCues` 再做一次activeIndex。Core的tick先发布position，后发布cueIndex；seek也依次写这两个独立Published属性。因此在更新交接或某个刷新帧，position已经进入下一句，而英文索引仍是上一句，旧呈现表达式即可读出“旧英文/新中文”。这不是两份SRT的时间差；40ms间隙与600ms短句使这种独立选择窗口更显眼。即使两个时间线文件完全相同，两个状态来源也不能保证配对。

修法：`PlayerPage.swift` / `SubtitleOverlay` 使用新 `PlayerSubtitleFrame(position:cues:)`，从单个position对已合并的BilingualCue时间线只做一次activeIndex，拿到一个不可变cue，再从这个cue同时取english/chinese；英文查词也接收这个同一cue。删除叠层内独立中文字幕时间线查询，完全不再用cueIndex决定叠层英文。两语言开关仍只是控制这一对的显示，全屏/音频当前句共用，不改右栏固定双语或查词会话。

边界测试还复现Double秒转毫秒直接Int截断会在部分整数边界落到前一毫秒，导致起点晚显示或终点残留；仅Mac呈现层统一round到最近毫秒再判定，不改Core时钟/进度/学习时长口径。两语言始终共用这一次量化与判定，不可能由本层生成不同cue的两种语言；间隙同时为空。无英文时仍使用既有merge产生的中文单语记录。

确定性验证：生成669对毫秒完全对齐的合成SRT，600ms一句、40ms间隙。对每句检查start−1/start/end−1/end/end+39，共3345个边界采样，故意让clock.cueIndex保留旧索引；再对合成第505/506条所在区间逐毫秒扫1241点，输出均同条或同为空。合成505条开始1128.600s、506条开始1129.240s，**这些是合成夹具时间，不冒充用户文件的真实506条时间**。旧表达式在新位置+旧索引下确定性读出 `EN-505 / 中-506`；新表达式取同一对。证据 `Fix4/mac-tests-final.log` 中 `J2 old split read` / `J2 synthetic` 两行。另测纯中文、字幕间隙与非有限位置。

用户真实1128.6s附近画面的逐帧复验未执行，仍由用户终验；这里的根因依据是旧代码的两个不同状态来源及可重现的中间状态，不谎称已经录制真实视频或实测原669条文件。

### 测试增量、构建与边界

- 基线 **130/130=MacLookup38+Core92**；最终 **134/134=MacLookup42+Core92，0 failures**。新增4项、删除0项，原130项及断言完整保留。新增 `Tests/MacLookupTests/PlayerFix4Tests.swift` 四项：`testProgressUsesCueDurationAndRecomputesAfterSeek`、`testFillAnimationStopsOnPauseAndRestartsFromSeekOrNextCue`、`test669AlignedPairsStayTogetherAtEveryBoundaryWithStaleCueIndex`、`testChineseOnlyAndSubtitleGapsUseSamePairedRecord`。证据 `Fix4/mac-baseline.log` / `mac-tests-final.log`。
- 开发中测试直接构造PlaybackClock因其init为internal而编译失败，改用既有公开PlaybackCoordinator.clock并冻结真实周期观察，不修改Core可见性；首次边界回归有35处断言红，定位为Double秒转整数毫秒截断，改呈现层量化后全绿。失败日志保留 `mac-tests-development.log`，未删断言。contactsd系统诊断与以往相同，不干预系统服务。
- `Tools/build_app.sh Release` 最终 **clean build通过**，固定证书SHA-1 `0EEE41C8B2328176C2A3AE2A1E805F97BD274857`，证书指纹与内外strict/deep校验成功，日志 `Fix4/mac-release-clean-build.log`。开发构建另存 `mac-release-development.log`，不冒充最终构建。
- 最终扫描build/.build中QA以外仅 `build/Lingoholism.app`，签名/二进制hash/分支见 `artifact-audit.json`、`signing-info.txt`。未启动新正式App做GUI验收，不触碰 `/Applications` 旧App与R2-Tools。
- 40个Core/iOS源码及iOS测试hash与本轮开始完全一致，`untouched-before.json` / `untouched-verification.json`留证。本轮只改Mac呈现代码、新增Mac测试及文档/工程文件；播放核心、查词、学习统计、钥匙串均未修改，未重复触发钥匙串授权。没有iOS测试/构建、runtime恢复或下载。`git diff --check`通过。

真实环境验证限于构建/签名；CALayer状态、合成字幕边界、既有原生宿主与AVPlayer回归属于隔离自动化验证。J1填充/滚动手感和J2真实视频短句边界仍待用户GUI终验。旧「Mac主控制行GUI未验（F3-6）」随新布局验收，不宣称单独已验。iOS hosted预计80、同模拟器覆盖安装/数据审计、真实iOS库9→8迁移及四字幕偏好仍为合并前门槛，本轮没有新增iOS验证结论。所有改动未提交，停下等待用户验收与明确收尾指令。


## 测试轮（2026-10-23）

范围：仍在 `codex/mac-player-layout` / HEAD=`302c3a932270c93e7afd5601130fd9b9fba78177`，未提交、未推送、未合并、未建PR。没有改任何产品代码；本轮只调整两份既有Mac测试文件：扩充J2采样，以及让自动播放视频用真正的H.264夹具。证据与日志位于 `build/QA/MacPlayerLayout/TestRound/`。

### T1 全量回归

**通过。** `swift test` 最终为 **134/134=MacLookup42+Core92，0 failures**，达到基线；测试没有失败或重跑才通过的flaky。为覆盖本轮测试脚手架改动，首轮、J2扩展后及H.264夹具后均全量通过。最终日志 `TestRound/mac-tests-final.log`；J2单项 `j2-dense-focused.log`；迁移独立复跑 `migration-independent.log`；视频/音频自动播放单项 `autoplay-real-fixtures.log`。

测试期间系统 `contactsd.persistence` 对通讯录存储返回NSXPC错误4097，相关用例仍通过；未操作系统服务。视频夹具测试初次编译将 `append` 写在 `AVAssetWriterInput` 而非PixelBufferAdaptor上，编译器报extra argument/type mismatch；修正测试夹具后单项与全套通过，没有改产品代码。

### T2 定向核验

| 项目 | 结果 | 证据与边界 |
| --- | --- | --- |
| J2 中英配对 | **通过** | `PlayerFix4Tests.test669AlignedPairsStayTogetherAtEveryBoundaryWithStaleCueIndex`：合成669对、600ms句长/40ms空隙；每句起止边界±1ms共4014点，全程每10ms共42817点，第505–506条连续1241ms逐毫秒扫描；故意保留旧`cueIndex`，新解析始终同条或同空。日志打印旧分读法会得`EN-505 / 中-506`，新配对通过。第505/506条时间是合成时间，不代表用户SRT的真实时间；真实视频肉眼核对留GUI终验。 |
| J1 进度填充 | **通过** | `testProgressUsesCueDurationAndRecomputesAfterSeek`核对clamp/0、25%、50%、100%、越界和倒退seek；`testFillAnimationStopsOnPauseAndRestartsFromSeekOrNextCue`断言暂停固定宽度且无动画、seek按新位置起算、下一句归零、结束满宽。未验证实际连续画面观感。 |
| schema4→5迁移 | **通过** | 独立新建schema4九表夹具，每表含非空代表性字段/样例数据（含notes与blob书签），单独执行`UserStoreMigrationTests` 2/2通过：变为schema5八表、notes及索引消失，其余表结构、行值、blob逐项相等；再次打开和`integrity_check=ok`。非用户生产库迁移。 |
| Release钥匙串静默 | **通过** | Release正式产物执行`--keychain-audit`，输出`authenticationUI=forbidden,status=0,R2AccessPresent=true,R2SecretPresent=true,DeepSeekPresent=true`；使用固定签名XPC路径，没有允许UI调用或授权弹窗。JSON见`keychain-release-no-ui.json`。 |
| 分隔线与侧栏 | **通过（自动化布局/偏好层）** | 拖动模型从720到420按10pt推进并反向，宽度映射单调、边界夹取；按下偏移3pt、拖动期间不落盘，释放值精确写入并由新模型读回。侧栏折叠常量断言70pt，`RootWindowView`边界为1pt `Rectangle`。真实拖鼠标无振荡手感、完整竖线观感留GUI终验。 |
| 字幕按钮解耦 | **通过** | `PlayerPreferenceTests.testSubtitleCycleOrderVisibilityAndPersistence`四态逐态核对播放器英文/中文可见值及持久化；`PlayerLayoutFixTests.testTranscriptStaysBilingualWithPlayerCaptionsOffAndExtendsBelowVideo`在字幕关闭时检查视频/音频逐句列表仍有完整英中两行。 |
| 工具栏几何 | **不通过（本轮缺多宽度视图测量；未观察到产品故障）** | 现有`testControlsFitCompactHeightAtNarrowPlayerWidth`只测360pt独立控制条，内容高度≤48pt且不溢出；`PlayerPage`源码将`PlaybackControls`放在播放器列。没有在多个完整窗口宽度下测量工具栏实际右边界是否等于分隔线、或是否侵入右栏。最小补证：分别打开约900/1200pt窗口的音频和视频页，记录分隔线、工具栏底色/控件、右栏左边界；若宽度不符，优先怀疑`PlayerPage.GeometryReader`中左右列的frame分配。 |
| 返回按钮 | **通过（导航状态/动作层）** | `PlayerFix3Tests.testBothPlayersReturnToOriginalRouteAndKeepPageState`核对首页、资料库、播客、词汇本四来源×视频/音频，并确认播放页内换媒体不覆盖来源；覆盖范围包含题定的首页/资料库两类。`PlayerPage`返回按钮调用同一动作。真实鼠标点按仍GUI终验。 |
| 音量 | **通过（源码视图+播放器状态）** | `PlaybackControls`视图树没有音量按钮/滑杆；`testCollapsedWidthAndPlayerUseSystemVolumeWithoutAttenuation`断言AVPlayer `volume=1`、`isMuted=false`。实际听感留GUI终验。 |
| 逐句选字复制/点词查词 | **通过（宿主视图/原生文本链）** | `testHostedTranscriptReceivesRealHitTestingAndMouseDrag`对英文、中文在完整列表宿主中选择并写入独立pasteboard，结果等于选区子串；`TranscriptTextTests`逐词单击验证UTF-16词位回调，拖动不触发查词或句跳。测试不覆盖真实手部拖选和系统Cmd+C手感。 |
| 自动播放 | **通过（真实AVPlayer夹具）** | 本轮测试夹具视频为32×32、12秒H.264 MP4，音频为12秒PCM WAV；视频/音频各从3秒保存进度进入，两者playing、rate>0、位置续播正确，查词暂停/恢复策略通过。 `autoplay-real-fixtures.log`与最终全量日志。 |
| 查词弹窗焦点/蓝框 | **不通过（缺实际视图层焦点断言；未观察到产品故障）** | 源码可见关闭按钮保留focusable并调用`focusEffectDisabled()`，词面无显式蓝色stroke；但本轮没有在弹窗获得键盘焦点后对关闭按钮焦点环做视图/渲染断言，也没有像素断言词面无蓝框。最小补证：逐句点词打开弹窗，等待焦点到关闭X，采集其视图层/截图并检查X周围及词面边框；若出现蓝框，优先怀疑`WordPopover`焦点转移与SwiftUI/AppKit焦点效果桥接。 |

本表两项“不通过”是自动化证据缺口，不是复现出的产品缺陷；没有编写修复代码。GUI终验应优先覆盖以上两项并确认分隔线/返回动作真实点击表现。

### T3 iOS 欠账

**仍阻塞（不计测试轮失败）。** 只尝试一次既有iPhone 17 Pro UDID `9CF40240-90B0-47FF-8A9A-AF778E8DB823` / iOS 26.5 hosted命令。`xcrun simctl list runtimes`只输出`== Runtimes ==`、没有可用runtime；`xcodebuild`日志`TestRound/ios-hosted-once.log`在`Resolve Package Graph`/`Resolved source packages`后约30秒没有进入构建或测试输出，按一次尝试边界Ctrl-C停止。命令未给出更具体的Xcode runtime错误，日志也没有记录可核实的退出码。随即停止，不重试、不安装runtime、不动模拟器配置；同一原因下模拟器覆盖安装审计与真实iOS 9→8迁移实测未执行，继续列为阻塞。

### T4 构建与仓库卫生

| 项目 | 结果 | 证据 |
| --- | --- | --- |
| Release固定签名clean build | **通过** | `Tools/build_app.sh Release`完成clean build；`mac-release-clean-build.log`含`BUILD SUCCEEDED`，固定R2-Tools Dev SHA-1=`0EEE41C8B2328176C2A3AE2A1E805F97BD274857`，签名身份/证书指纹正确，最终`codesign --verify --deep --strict`通过。签名详情`build/signing-info.txt`。 |
| 正式App唯一性 | **通过** | 扫描`build/**/*.app`，QA外仅`build/Lingoholism.app`一份；QA目录保留的四份iOS旧审计App不属于正式构建。正式Release的三密钥静默审计随后成功。 |
| 分支、提交与main | **通过** | 分支=`codex/mac-player-layout`，HEAD=`302c3a932270c93e7afd5601130fd9b9fba78177`；`main`和`302c3a9`解析到同一SHA。没有新提交/暂存/推送/合并/PR，既有工作区继续保持未提交。`git diff --check`通过。 |

### 待用户 GUI 终验

- 用真实鼠标连续拖分隔线、观察右栏单调变化/松手落点；折叠侧栏实际70pt及右边界竖线全高观感。
- 多个窗口宽度下核对工具栏右边界与播放器列、紧凑单行高度及右栏不被贯穿。
- 视频/音频从首页和资料库实际点入/返回；播放状态与系统音量听感。
- 真实拖选英文/中文、Cmd+C粘贴内容、单击词查词；查词弹窗关闭X焦点环及词面蓝框。
- 连续平滑滚动与手动滚动/选字后的跟随行为；进度填充在播放、暂停、seek和切句时的观感。
- 使用真实S01E01短句视频在505–507附近逐帧肉眼复核中英没有错条；自动化夹具不代替这项实片复核。
- iOS hosted、覆盖安装与真实库迁移欠账已在本报告末尾「iOS 欠账清理」复核；四项原始偏好因专用机当时没有持久用户库而无法与历史差异对照，仍阻塞。


## iOS 欠账清理（2026-10-23）

范围：仅验证和审计，没有修改功能/产品代码，没有提交、推送、合并或建PR。仓库仍为 `codex/mac-player-layout`；本节用的测试机现固定为下列名称与UDID。

### 测试机

| 结果 | 证据 |
| --- | --- |
| **通过** | `xcrun simctl list devices available` 显示 `-- iOS 26.5 --` 下 `Lingoholism测试机 (93894C3F-DEED-488C-85E9-5602C99ED787) (Booted)`。`simctl`显示名称无空格；即用户称「Lingoholism 测试机」的专用机。原始列表保存在 `build/QA/iOSDebt/simulator-list.txt`。后续iOS测试、覆盖安装和迁移均只用此UDID；没有改设备配置或安装runtime。 |

### D1 iOS hosted 全量

**通过。** `LingoholismiOSTests` 全量在指定专用机运行一次，**80 passed / 0 failed / 0 skipped / 0 expected failures**，结果 `Passed`，约15.3秒；没有失败后重跑或flaky。证据：`build/QA/iOSDebt/hosted-tests.log`、`hosted-summary.json`、`Hosted-20261023.xcresult`。命令固定 `-parallel-testing-enabled NO -only-testing:LingoholismiOSTests test`。Xcode输出包含 `invalidDigitCount(94232)` scheme元数据诊断、AVFoundation `FigFilePlayer err=-12864` 与测试音频环境告警；均无失败用例对应，未重跑。

### D2 覆盖安装审计

**通过。** 旧版从不可变 `302c3a9` 的 `git archive` 导出到 `build/QA/iOSDebt/LegacySource`，使用独立DerivedData构建；忽略的只读词典资源从当前同一构建复制，SHA-256一致，旧版 `BUILD SUCCEEDED`、bundle ID `com.slade2.lingoholism.ios.v1`、版本 `0.1.0 (1)`。当前分支Debug构建来自本轮D1专用DerivedData，bundle ID/版本相同。旧版和当前版均在专用机安装，未接触用户Mac库或实体设备。

先把 I3 隔离GUI夹具 `build/QA/I3/GUI-Review/User` 的真实SQLite副本及其媒体放入旧版App Support。schema4九表，代表数据：local_media 1、playback_daily 3、playback_progress 1、review_events 4、vocabulary 4、settings 6；WAV及中英SRT各一份。旧版正常启动截图 `build/QA/iOSDebt/D2/old-app-launch.png` 显示该音频卡片、16%进度和「已收录4词」。覆盖当前分支后正常启动截图 `current-app-after-upgrade.png`；在Device Hub打开该既有音频，AX返回「双语字幕已加载」，逐句英中字幕可见（如 `We run through the park.` / `我们跑过公园。`）。首页仍显示原媒体与4词。

迁移前后清单为 `D2/before-manifest.json` / `D2/after-manifest.json`：user_version 4→5、9→8表、notes表消失；其余8表的逐行SHA-256、表/索引结构SHA-256完全一致；3个媒体/字幕文件大小与SHA-256完全一致；`integrity_check=ok`。系统重装后容器UUID变化，但上述数据与文件均保留。

### D3 iOS 9→8 表迁移实测

**通过。** 使用第二份独立副本，不复用D2安装后的库：源仍为I3 GUI-Review隔离QA SQLite；克隆后只在副本的旧notes表加一条符合36字符UUID约束的迁移样例。副本先在旧版运行，安装当前分支后正常启动，由应用实际执行迁移。旧/新截图为 `D3/legacy-before-migration.png`、`D3/current-after-migration.png`。

证据 `D3/before-manifest.json` / `after-manifest.json`：迁移前schema4九表且notes有1行；迁移后schema5八表、notes表和该行消失。其余八表行数/数据哈希及表/索引结构哈希逐项相同，三个关联WAV/SRT文件SHA-256相同，`integrity_check=ok`。迁移后正常启动并打开媒体的画面为 `D3/current-player-after-migration.png`，可见「双语字幕已加载」及逐句英中内容。D2/D3都只使用 `build/QA` 的隔离QA库副本；未读取或改写Mac正式库、用户真机库或原I3源夹具。

### D4 四项字幕偏好

**仍阻塞：原始当前值不可比较，历史「底部中文」差异原因未定位。** D1后、任何D2/D3夹具写入前读取专用机App数据容器：没有 `Library/Application Support/Lingoholism/user.sqlite`，也没有App偏好plist；因此持久层四键当时均为**缺失/无值**，不能报告成 `false`。同容器里只看到XCTest主动使用的 `tmp/Lingoholism-Hosted-…/User/user.sqlite`；该临时库只有 `player.subtitle.en=true`、`player.subtitle.zh=true`，两个列表字幕键缺失，不代表正式App的既有状态。前置读取留档 `build/QA/iOSDebt/D4/before-QA-fixture.json`。

为D2/D3复制的I3 `GUI-Review` QA夹具本身四项均为 `true`；当前模拟器迁移后的QA库读值也都是 `true`（`after-QA-fixture.json`）。这是本轮按审计口径装入的测试数据，不是设备在测试前的偏好；本轮没有在设置界面切换或单独写入四键。测试前状态与后续QA状态分别记录，未用后者替代前者。

| 偏好键 | D1后、夹具写入前持久值 | D2/D3后当前QA夹具值 |
| --- | --- | --- |
| `subtitle.en` | 缺失 | `true` |
| `subtitle.zh` | 缺失 | `true` |
| `player.subtitle.en` | 缺失 | `true` |
| `player.subtitle.zh` | 缺失 | `true` |

I2 Fix4保留的原始 `state-after-ui.json` 记四项全 `true`，视频GUI日志中的底部「中文」按钮也为 `Selected`；但既有 `agent.md` 的I3收尾记录称当时曾观察到底部中文 `false`。当前留存原始产物无法复现该false读值，也没有记录其采样时点。定位结论：冲突位于历史观察与恢复后状态之间；可能是恢复前瞬时UI状态或记录口径差异，但证据不足以选定原因。需以用户指定的偏好状态/有数据的设备快照复核；本轮未擅自改偏好。

### 结论与余项

D1、D2、D3通过；**D4仍阻塞，故「Mac改版分支的合并前iOS门槛已清」尚不能成立**。当前专用机在D2/D3后保留的是 `build/QA` 隔离夹具迁移到schema5后的QA数据。若后续需要把该机恢复成指定用户状态，应按用户确认的偏好/数据快照处理；本轮不删除或伪造恢复值。

此前Mac测试轮列出的真实鼠标拖选/Cmd+C手感、连续平滑滚动、进度填充实际观感、真实S01E01第505–507附近逐帧错条肉眼复核、窗口工具栏边界、弹窗焦点环/词面蓝框等GUI终验项仍有效，自动化与本节iOS验证不替代这些实机观感核验。


## 收尾（2026-10-23）

- 用户已完成Mac GUI终验并明确通过（2026-10-23）。旧遗留项「Mac主控制行GUI未验（F3-6）」由本轮新布局验收一并覆盖；不宣称曾单独验证。
- D4按用户决定结案。证据要点：专用机在写入测试夹具前没有持久用户库，四个字幕偏好键均缺失；I2原始快照四键全为`true`；「底部中文=false」只存在于旧文字记录，没有原始产物可复现，故该差异不再阻塞。
- D1–D3已通过：iOS hosted 80/80、同一专用模拟器覆盖安装、schema 9→8迁移及其余数据保全审计。iOS合并门已清。
