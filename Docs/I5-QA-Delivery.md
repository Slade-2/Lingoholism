# I5 · QA 收尾与交付报告

## 执行基线与状态

- 工作分支：`codex/i5-qa`，从 `185d5cf41ad26b386e49102cc6a71d25dfb10e65` 建立；当前仍无提交。
- 未创建 PR、未合并、未推送；等用户在模拟器/真机测试通过并明确授权后再提交。
- I4 双端同步已跳过。本轮没有实现同步；所有同步失败恢复检查均为**不适用（I4 已跳过）**。
- QA 临时数据库均在模拟器 App `Library/Caches/I5-QA-20261026-*` 或 hosted 测试 `tmp/Lingoholism-Hosted-*` 隔离目录，已逐项清理。未访问真实用户数据库。
- Mac SwiftPM Keychain 测试使用一次性 `build/QA/I5-QA/Keychain/I5-tests.keychain-db`；测试后已删除，并核对原默认 Keychain 和搜索列表完全恢复。Mac 签名构建读取了既有 `R2-Tools Dev` 身份以完成构建，没有改动该身份或用户条目。

## 逐项交付

### 1. 屏幕状态矩阵走查

按源矩阵 24 个状态逐行映射到实现、截图、结果和缺口；Rendered、Spec-only、Needs visual 原始设计标记均保留。映射表：[Matrix-Evidence.csv](../build/QA/I5-QA/Matrix/Matrix-Evidence.csv)，截图：[Matrix/Screenshots](../build/QA/I5-QA/Matrix/Screenshots)，通过结果：[matrix-final2.log](../build/QA/I5-QA/Logs/matrix-final2.log) 与 [Matrix-Final2.xcresult](../build/QA/I5-QA/Matrix/Matrix-Final2.xcresult)。主走查 4/4 测试通过，包含 Home、Library、视频、播客、Vocabulary、Review、Settings、离线缓存、空态/网络错误及播放器状态。

实际缺口已在矩阵逐项标明：Library 没有 Downloads/Favorites 筛选；播放器没有 Notes 编辑/历史入口；播放器菜单没有 Notes/About 分段（About 页面在 Settings 下）；Podcast 无转录与离线组合只分别覆盖了“本地播客无转录”和“缓存视频离线播放”，没有覆盖同一播客素材的完整组合。上述属于产品功能缺口或未覆盖状态，本轮未扩展产品功能。

### 2. 尺寸抽查

专用测试模拟器“Lingoholism测试机”是 iPhone 17 Pro、iOS 26.5，另建 iPhone SE（第 3 代）窄屏模拟器。两机均走查了首页、资料库、词汇本、Review、播放器、设置；截图见 [DynamicType](../build/QA/I5-QA/Matrix/DynamicType)。SE 额外检查了窄屏布局与触控控件可达。临时 SE 模拟器已删除；专用主模拟器保留。

### 3. Dynamic Type

在两个模拟器以最大辅助字号复查主要页面。发现并修复紧凑页头尾部按钮与设置入口相挤、播放器固定高度控件文字溢出：

- [Components.swift](../Sources/LingoholismiOS/Components.swift#L131)：页头尾部操作在 `DynamicTypeSize.xxxLarge` 封顶，避免挤压设置入口。
- [PlayerView.swift](../Sources/LingoholismiOS/PlayerView.swift#L43)：紧凑播放条、播放控制、视频页头与画面字幕在 `.xxxLarge` 封顶；没有改变播放状态、字幕时间轴或点词逻辑。

修复后 17 Pro 与 SE 大字号测试各 1/1 通过，播放器上一句/下一句/字幕循环/速度/跟随及播放按钮均可见、在屏且可点。证据：[iPhone17 log](../build/QA/I5-QA/Logs/matrix-iphone17-dynamic-fixed3.log)、[SE log](../build/QA/I5-QA/Logs/matrix-se-dynamic-fixed.log)、修复后截图 [After-iPhone17](../build/QA/I5-QA/Matrix/DynamicType/After-iPhone17) / [After-SE](../build/QA/I5-QA/Matrix/DynamicType/After-SE)。修复前截图也保留在 `DynamicType/Before-*`。

### 4. VoiceOver 抽查

通过 UI accessibility tree 检查点词 Sheet 的“朗读单词”“加入生词本”标签，播放速度、上一句、下一句、字幕循环、播放进度标签，以及四档评分 Again / Hard / Good / Easy 标签和间隔。抽查按钮尺寸断言覆盖点词入口、播放控制与评分目标。记录见 [matrix-final2.log](../build/QA/I5-QA/Logs/matrix-final2.log)。这验证的是标签与控件树；真机 VoiceOver 实际朗读、焦点次序与观感仍待用户终验。

### 5. QA 清单勾选

源清单未改，逐项审计副本在 [Design_QA_Checklist-I5.md](../build/QA/I5-QA/Design_QA_Checklist-I5.md)。每项明确标“有证据”“部分”或“未验证”，附日志/截图/实现位置；没有将未知项默认勾为通过。

### 6. 弱网与离线

- **缓存索引冷启动**：隔离种子含旧 `IndexCache` 索引与本地媒体缓存；模拟器 Debug 专用断网注入返回 `URLError(.notConnectedToInternet)`。冷启动后显示缓存索引与过期提示，确认条目仍能浏览。证据：`Matrix/Screenshots/I5 Offline Cached Index Cold Launch.png`。
- **完整缓存媒体**：打开上述缓存视频并实际播放，验证完整缓存路径无需网络。证据：`Matrix/Screenshots/I5 Offline Cached Media Playback.png`，以及全量测试 `MediaCacheTests.testCompletePlaybackBypassesKeychainAndNetwork`。
- **飞行模式系统开关**：未验证。当前 simctl 没有飞行模式控制项；上述注入验证离线回退逻辑，不冒称真实系统飞行模式。
- **presigned 过期重签**：iOS 全量 hosted 测试 `ProgressiveMediaTests.testForbiddenResponseResignsExactlyOnce` 通过，受控 403 后只重签一次，验证请求/签名次数与续传字节；不是对真实 R2 服务或真实弱网的现场测试。证据：[ios-full-tests.log](../build/QA/I5-QA/Logs/ios-full-tests.log)、[ProgressiveMediaTests.swift](../Tests/LingoCoreTests/ProgressiveMediaTests.swift)。
- **同步失败恢复**：不适用（I4 已跳过）。

### 7. 走查问题与修复

- 网络错误提示曾被 `scenePhase == .active` 后的快照覆盖成原始底层错误。修复 [IOSAppModel.swift](../Sources/LingoholismiOS/IOSAppModel.swift#L112)：保存刷新失败提示；网络错误显示本地化信息；刷新成功后清除覆盖。空资料库与网络错误 UI 复测通过，见 `Matrix/Screenshots/I5 Library Network Error.png`。
- 最大辅助字号下紧凑页头与播放器控件溢出，按第 3 项修复并在两种尺寸模拟器复测。
- 没有修复或实现 Downloads/Favorites、Notes、同步等产品功能；这些超出本轮许可范围，保留在残余问题清单。

### 8. 全量回归

- Mac Release 构建：`Tools/build_app.sh Release`，BUILD SUCCEEDED。
- Mac 全量测试：`swift test`，MacLookupTests 44 + LingoCoreTests 92，共 136 项，0 失败。Keychain round-trip 在一次性 QA Keychain 上运行。
- iOS Release 设备构建：generic iOS、`CODE_SIGNING_ALLOWED=NO`，BUILD SUCCEEDED。
- iOS hosted 全量测试：专用 iPhone 17 Pro 模拟器，100 个 hosted 测试 + 2 个 UI 测试，0 失败。
- 日志：[Mac build](../build/QA/I5-QA/Logs/mac-release-build.log)、[Mac tests](../build/QA/I5-QA/Logs/mac-full-tests.log)、[iOS Release build](../build/QA/I5-QA/Logs/ios-release-device-build.log)、[iOS tests](../build/QA/I5-QA/Logs/ios-full-tests.log)。

### 9. 版本与构建说明

两端均为 `0.1.0 (1)`；Mac/iOS Bundle ID、最低系统、签名方式、完整命令与回归结果见 [I5-Build-Notes.md](I5-Build-Notes.md)。

### 10. 交付物清单

- 本报告：`Docs/I5-QA-Delivery.md`。
- 构建与版本说明：`Docs/I5-Build-Notes.md`。
- 一页真机安装与 7 天续签说明：`Docs/I5-iOS-Install-Guide.md`。
- 忽略目录下 QA 证据：`build/QA/I5-QA/Matrix/`（24 行状态表、29 张矩阵截图、两机修复前后 Dynamic Type 截图、xcresult 与 manifest）。
- 设计包只读归档：`build/QA/I5-QA/Design-Package/Lingoholism_iOS_UI_Package/`；18 个文件 SHA-256 与源包一致，清单在 `Design-Package/sha256-manifest.txt`。
- 带临时 I5 注入的 UI harness 与原始源码备份只存于 `build/QA/I5-QA/QA-Harness/`、`Backup/`，均未留在产品源码或测试目标中。
- Mac/iOS 构建与全量测试日志、模拟器偏好前后快照、Keychain 前后快照均在 `build/QA/I5-QA/Logs/`。

### 11. 仓库卫生与恢复核对

- QA 产物及设计包归档在 `build/QA/I5-QA/`，由 `.gitignore` 排除；源设计包没有改动，归档副本校验通过。
- 两台模拟器的 Appearance=`light`、Content Size=`large`、Increase Contrast=`disabled` 已恢复，核对记录见 `Logs/simulator-ui-state-after.txt`。
- `I5-QA-20261026-*` 缓存种子、全量 hosted 测试的 `Lingoholism-Hosted-*` 临时目录、路径诊断 scratch 和临时 SE 模拟器均已清理。真实 App Support 数据库未读写。
- Mac 临时 Keychain 已删；默认 Keychain 与搜索列表与运行前完全一致，见 `Logs/keychain-before.txt`、`keychain-after.txt`。

### 12. 现有行为与范围约束

本轮没有新增产品功能、没有改主题 token、没有改同步功能；iOS 仍为浅色、iPhone only。唯一播放器相关改动是极大字号下的紧凑排版保护；播放、字幕和点词逻辑未变。未修改 `/Applications` 内容；未自动化触碰真机。

## 用户终验清单

请只在用户的 iPhone 17 Pro 上逐项检查，结果以实机为准：

1. **全页布局与触控**：安装后遍历 Home、Library、视频、播客、Vocabulary、Review、Settings。预期系统安全区正常；没有内容盖住搜索、评分或播放器控件；横向筛选可滑动；主要操作区域容易点中。
2. **真机 VoiceOver**：开启 VoiceOver，依次检查点词 Sheet、“朗读单词”“加入生词本”、播放控制、Again/Hard/Good/Easy。预期标签准确、焦点顺序合理、关键控件可操作；关闭 Sheet 后播放状态按原行为恢复。
3. **来电中断**：播放视频或播客时接入来电并结束通话。预期 App 不崩溃，恢复后播放状态和进度合理。
4. **耳机拔出**：播放中拔下有线耳机或断开蓝牙耳机。预期声音按系统路由规则处理，App 控件/字幕状态不乱。
5. **低电量提示遮挡**：在低电量状态触发系统提示。预期系统提示关闭后播放器控制仍在屏内且可操作。
6. **后台音频和锁屏**：将播客送入后台、锁屏并操作系统播放控件。预期音频、暂停/继续和锁屏信息符合系统行为。
7. **实机离线**：先联网刷新并完整播放一次可缓存媒体，再开飞行模式冷启动。预期显示缓存索引过期状态，完整缓存媒体可播放；无法访问网络的项目给出清楚错误。

**范围外或尚无设备条件的核验**：iOS 17 真机最低门槛；真实弱网/真实 presigned URL 过期重签；Reduce Motion 全流程；极长字幕/词条边界；第三方真实媒体封面授权审查。I4 双端同步仍不适用。

## 残余问题清单

1. Library 的 Downloads/Favorites 筛选尚未实现（设计状态为 Spec-only）。
2. 播放器 Notes 编辑/历史尚未实现；播放器菜单没有 Notes/About 分段，About 目前在 Settings。
3. Podcast “无转录 + 离线”在同一远端素材上的组合没有验证；已分别验证本地无转录播客和缓存视频离线播放。
4. 真实 iPhone 17 Pro 上的来电、耳机拔出、低电量遮挡、VoiceOver 观感、触控手感、后台音频/锁屏控制等待用户终验。
5. 模拟器未执行系统飞行模式开关；离线行为通过 Debug 专用网络错误注入覆盖。
6. 没有执行真实网络延迟/真实 R2 presigned URL 过期请求；过期重签由 403 mock/controlled test 验证。
7. 横向筛选实际滑动/焦点遍历、极长词条/字幕压力、Reduce Motion 流程、第三方真实封面授权未验。
8. 无 iOS 17 真机，最低系统设备门槛未验（范围外）。
9. I4 双端同步失败恢复不适用（I4 已跳过），未实现任何同步功能。

## 提交与版本控制状态

- 当前分支 `codex/i5-qa`，HEAD 仍为 `185d5cf`；**本轮所有源码与三份 Docs 文档均未提交**，未创建 PR、未推送、未合并。
- 修改源码：`Sources/LingoholismiOS/Components.swift`、`IOSAppModel.swift`、`PlayerView.swift`。新增文档：`Docs/I5-QA-Delivery.md`、`Docs/I5-Build-Notes.md`、`Docs/I5-iOS-Install-Guide.md`。
- `build/QA/I5-QA/**` 由仓库 `.gitignore` 排除；其中是截图、构建产物、测试结果、隔离 harness、临时素材与归档副本，不进入版本控制。
- 创建分支前工作区原有 `Docs/iOS-Player-Layout-Delivery.md` 修改和 `Docs/Task-iOS-Player-Layout.md` 未跟踪文件已保留在 `stash@{0}`（`preserve pre-I5 user changes`），没有混入本轮分支。
