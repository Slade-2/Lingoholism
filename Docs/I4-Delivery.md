# I4 双端 R2 文件同步 · 任务与交付记录

工作分支：`codex/i4-r2-sync`，基点 `55ccc302daab697f79a8f0dd5724ceee7ce0bf1b`。截至本记录，全部改动未暂存、未提交、未推送；没有 PR 或合并。

## 编号需求检查

| 编号 | 状态 | 实现文件与位置 |
| --- | --- | --- |
| 1 | 已实现代码；真实双端待验 | `Sources/LingoCore/UserStore+Sync.swift:4-24` 仅提取词汇、复习事件和 `r2:` 播放位置/完成状态；`:25-62` 合并写回。`Sources/LingoCore/R2Sync.swift:128-151` 双向读、合并、上传。 |
| 2 | 已实现代码 | `Sources/LingoCore/UserStore+Sync.swift:4-24` 显式列白名单；本地媒体关联 ID 从词汇传输记录中剔除，`playback_progress` 限 `r2:`，仅有时长的元数据行和时长字段均不传输。不读取设置、媒体缓存、词典、AI cache；`ai_explanation` 不传输并在写回时保留本机值（`:39-50`）。 |
| 3 | 已实现代码；R2 权限待验 | `Sources/LingoCore/R2Sync.swift:67-96` 传输只接受 `sync/mac.json` 和 `sync/ios.json`；`Sources/LingoCore/ServiceConnections.swift:93-98` 仅为 `sync/` 签 PUT。原有 `signedGET` 仍为只读资料库路径。 |
| 4 | 已实现代码；真实冲突待验 | `Sources/LingoCore/R2Sync.swift:106-126` 按解析后的更新时间比较，等时墓碑优先、内容作确定性平局处理；`Sources/LingoCore/UserStore+Sync.swift:25-36` 把被覆盖的内容和赢家内容写入本机 `sync_conflicts`。`Sources/LingoCore/UserStore.swift:114-156` 本地变更使用递增毫秒时间戳。 |
| 5 | 已实现代码；GUI 待验 | Mac：`Sources/LingoholismMac/RootWindowView.swift:25-29` 启动、激活与非阻塞状态，`SettingsView.swift:29-35` 手动按钮；iOS：`Sources/LingoholismiOS/LingoholismiOSApp.swift:26-30` 启动/前台，`RootView.swift:41-42` 状态与提示，`SettingsView.swift:40-45` 按钮。双端 `AppModel.swift:142-159` / `IOSAppModel.swift:119-135` 显示结果并写系统日志。 |
| 6 | 已实现代码；真实旧库待验 | `Sources/LingoCore/R2Sync.swift:135-150` 每端读取本机与两个固定快照，按记录合并；`Sources/LingoCore/UserStore+Sync.swift:25-62` 事务写回，不整库覆盖。 |
| 7 | 已实现代码 | `Sources/LingoCore/UserStore.swift:130-139,171` 删除时保留按 lemma 索引的墓碑；`UserStore+Sync.swift:13-15,39-50` 墓碑参与合并并删除对端旧行；重新添加时移除墓碑（`UserStore.swift:114-121`）。 |
| 8 | 已实现代码；真实断网待验 | `Sources/LingoCore/R2Sync.swift:128-151` 远端失败抛错、本机事务数据保留；`:160-177` 联网恢复事件触发重试。两端状态为非模态文字提示，无弹窗重试循环。 |
| 9 | 已实现代码 | 所有合并、文件传输、联网监测集中在 `Sources/LingoCore/R2Sync.swift` 与 `UserStore+Sync.swift`；双端 AppModel 只接 Keychain、状态和 UI。 |
| 10 | **部分实现** | `R2SyncTransport` 只接受 R2 Access Key ID / Secret Access Key，不包含 DeepSeek key，快照白名单也不含凭据。测试只使用 `Tests/LingoCoreTests/R2SyncTests.swift` 的内存传输和临时 SQLite。**字面上的“同步过程不得读取任何 R2 或 DeepSeek 凭据”未实现**：现有 Keychain 将三项凭据编码在同一记录；Mac/iOS 的 `syncNow` 必须读取该 Keychain 记录取得 R2 密钥完成 SigV4 签名。凭据没有上传、写入日志或写入同步库。要完全禁止读取需改变凭据/签名架构，与当前“仅本机 Keychain + R2 无后端签名”约束冲突。 |
| 11 | 已实现代码；GUI 待验 | 播放页与字幕实现未改。新增 UI 只改上述根视图与设置页，使用既有 `LingoColors` / `lingoTheme` token。iOS App 的浅色设置、设备目标未改。 |
| 12 | 已完成定向测试 | `Tests/LingoCoreTests/R2SyncTests.swift`：首次合并、词汇冲突与审计、删除/离线/重连/再新增、R2 条目进度、复习事件、不同步字段、固定 `sync/` 写路径及污染快照拒绝写回。`UserStoreMigrationTests.swift`、`FoundationTests.swift`、`IOSFoundationTests.swift` 更新 schema 6 断言。 |

## 已执行验证

- **真实本机工具链，未连真实 R2：** Mac Debug arm64 clean build、iOS Simulator generic Debug clean build 均 `BUILD SUCCEEDED`，记录在忽略版本控制的 `build/QA/i4-mac-build.log`、`i4-ios-build.log`。
- **仅合成夹具：** `R2SyncTests` 5/5，`UserStoreMigrationTests` 2/2；schema/无密钥、iOS 旧迁移、GET 签名三个定向测试各 1/1，日志在 `build/QA/i4-*-tests.log`。夹具使用临时 SQLite 和内存传输，未连接账号或读真实用户库。
- **失败与修正：** 首次定向测试有 4 个断言失败：冲突审计断言转义错误、删除夹具时间设在运行时间之后；已修夹具，最终 5/5。新增白名单断言首次编译漏 `try`，已修。早期探索性 `swift test --filter LingoCoreTests` 有 7 个 schema 版本/表数旧断言失败，已更新相关断言并分别定向重测通过；完整套件未重跑，符合本轮验证边界。
- **未执行：** 真实 R2 PUT/GET 与权限、真实 Mac↔iPhone 联调、完整测试套件、有界 GUI/真机观感、真实数据迁移、设备断网/重连事件。由后续独立测试轮与用户终验完成。

## 失败可查与版本控制

同步异常在 `Sources/LingoholismMac/AppModel.swift:153-156` 和 `Sources/LingoholismiOS/IOSAppModel.swift:129-132` 写系统日志，同时显示状态与单次非阻塞提示；`R2SyncEngine` 抛错，不吞失败。冲突输方在各自本机 `sync_conflicts` 留存快照；不包含 Keychain 凭据。

当前全部源码、测试、本文和 `agent.md` 均未提交。`build/QA/` 内构建产物与日志由现有 Git 忽略规则排除，原因是本机验证产物，不进入源码版本控制。没有访问真实同步前缀、没有清理真实账号对象、没有触碰 `/Applications`。
