# I4 测试轮报告

测试日期：2026-11-05（America/New_York）  
分支：`codex/i4-r2-sync`  
开发轮提交：`d932ebdd2a013d4f504b8db571130e1312728c66`（`I4 R2 file sync`）  
额度快照：周窗口已用 0%，下次重置 2026-11-11 19:14 EST（Codex usage limits）

本轮仅做测试、只读核查与报告，没有修改功能代码。第 0 步把开发轮 17 个已核对文件合成一个提交；`build/QA/` 日志和构建产物被 `.gitignore` 排除，没有进入提交。未推送、未建 PR、未合并。

## 结果摘要

- `swift test`：LingoCoreTests 101/101、MacLookupTests 44/44，共 145/145 通过；定向 `R2SyncTests` 5/5 通过。
- Mac Debug arm64 clean build、iOS Simulator generic Debug clean build 均 `BUILD SUCCEEDED`，日志中没有编译 error。iOS hosted/UI 测试目标也成功 `build-for-testing`，但无法在没有 Simulator runtime/device 的环境中执行。
- R2 桶基线和启动 App 后的清单一致；`sync/` 仍为空，真实同步没有完成。启动的分支 App 显示 Keychain 读取失败 `-25291`，而设置页按钮的 CUA 操作返回 `noWindowsAvailable`，无法触发手动同步。
- **迁移核查未完成，且出现重要红线偏差**：启动分支 App 前没有先复制 live `user.sqlite`。App 的 `AppModel.reload()` 默认打开用户 Application Support 下的 `user.sqlite`，`UserStore(url:)` 会自动迁移。无法确认启动前的 schema，也无法排除这次启动已在 live 库执行 schema 6 迁移。没有尝试回滚；之后停止了对 live 库的访问并关闭 App。

## 第 0 步：提交

- 开工时分支为 `codex/i4-r2-sync`，HEAD 为基点 `55ccc302daab697f79a8f0dd5724ceee7ce0bf1b`。
- 开工工作区的已跟踪改动和 4 个未跟踪开发产物均与 `Docs/I4-Delivery.md` 描述一致：该交付记录、两个同步源码文件、同步测试。没有无法确认的文件。
- `build/QA/i4-*.log` 等日志和产物被忽略；唯一提交为 `d932ebd`。提交后未做其他版本控制动作。

## 第 1 步：测试套件

| 套件 | 结果 |
| --- | ---: |
| LingoCoreTests | 101/101，通过 |
| MacLookupTests | 44/44，通过 |
| `swift test` 合计 | 145/145，通过 |
| 定向 `R2SyncTests` | 5/5，通过 |
| Xcode iOS hosted/UI 测试执行 | 未执行；没有可用 Simulator runtime/device |

完整输出保存在 `build/QA/i4-test-swift-full.log`，定向输出在 `build/QA/i4-test-r2sync.log`。全量输出中 MacLookupTests 期间出现 Contacts/CoreData `NSXPCConnection` Code 4097 诊断，但相关 XCTest 均通过；本轮没有修改或规避该系统诊断。

开发轮提到的 7 个 schema 断言逐一核对如下，均在全量套件中实际执行并通过：

1. `FoundationTests.testUserDatabaseSchemaPersistenceAndNoSecrets`：新库表数为 10。
2. `IOSFoundationTests.testSchema3MigrationPreservesMacBookmarksAndAddsManagedFilename`：迁移后的 `user_version` 为 6。
3. `UserStoreMigrationTests.testSchema4DropsNotesAndPreservesEveryOtherTableAndIndex`：迁移后的 `user_version` 为 6。
4. 同一迁移测试：迁移后的表数为 10。
5. 同一迁移测试：过滤新增 `sync_*` 表后，旧 schema/index 与迁移前一致。
6. `UserStoreMigrationTests.testNewAndReopenedStoreHasExactlyEightTablesWithoutNotes`：新库表集合包含原 8 表及 `sync_tombstones`、`sync_conflicts`。
7. 同一新库测试：`user_version` 为 6。

`R2SyncTests` 定向运行覆盖首次合并、冲突审计、删除/离线/重连/再新增、R2 进度/复习事件、不同步字段、固定写路径和污染远端快照拒绝回传，结果 5/5。`testMalformedRemoteSnapshotCannotBeReuploaded` 在全量与定向运行中均通过。

另外尝试对指定 UDID `93894C3F-DEED-488C-85E9-5602C99ED787` 执行 Xcode iOS hosted/UI 测试。`xcrun simctl list runtimes` 和 `simctl list devices available` 均为空；Xcode 命令解析包后停在写入 `.xcresult`，约一分钟没有开始构建或测试，随后中止。因此 iOS test targets 的通过/失败计数为**未执行**，不能算作通过。测试目标源码已通过 `build-for-testing` 编译。

## 第 2 步：clean build

| 构建 | 结果 | 日志 |
| --- | --- | --- |
| Mac Debug arm64 clean build | `BUILD SUCCEEDED`，0 error | `build/QA/i4-test-mac-build.log` |
| iOS Simulator generic Debug clean build | `BUILD SUCCEEDED`，0 error | `build/QA/i4-test-ios-build.log` |
| iOS hosted/UI test targets 编译 | `TEST BUILD SUCCEEDED`，0 error | `build/QA/i4-test-ios-target-build.log` |

Mac 日志保留既有 ReviewView `Combine.Publishers.Autoconnect` 导入警告，以及 AppIntents 元数据跳过提示；iOS 日志有 AppIntents 元数据跳过提示。均不影响本次构建结果。

## 第 3 步：真实 R2 冒烟

在 Cloudflare R2 控制台只读取对象清单，没有下载媒体。桶为 `media`。基线和分支 App 启动后的根清单如下：

访问控制台使用浏览器已保存的登录方式；登录流程显示可选 MFA 设置提示时，选择了“暂不设置”以进入已有账户，没有启用、关闭或重配 MFA，也没有更改 bucket、Access Key 或权限设置。

| key / 前缀 | 基线 | 启动 App 后 |
| --- | --- | --- |
| `audio/` | 前缀入口；目录为空 | 不变 |
| `sync/` | 前缀入口；目录为空 | 不变，未出现快照 |
| `video/` | 前缀入口；目录为空 | 不变 |
| `library.backup.json` | 1.8 kB，05 Nov 2026 21:41:41 EST | 大小与修改时间不变 |
| `library.json` | 1.77 kB，05 Nov 2026 21:41:41 EST | 大小与修改时间不变 |

基线和启动后对象集合相同；没有新增或改动 `sync/` 以外对象，尤其两个 library JSON 未变。桶界面显示总量 285.62 MB，前后相同。控制台浏览期间 A 类操作计数从 8 到 16、B 类从 32 到 34；这是操作计数变化，不是对象清单变化。

真实同步本身**未完成**：分支 App 启动后显示 Keychain 读取失败 `-25291`，最近同步仍为“尚未同步”。没有 `sync/mac.json`，也没有读回快照。设置页按钮无法由当前 CUA 控制器点击（`noWindowsAvailable`），所以没有声称手动按钮或真实签名传输通过。App 已关闭。

## 第 4 步：真实数据迁移

**未完成。** 启动分支 App 前未创建 live `user.sqlite` 副本。后来查阅代码确认 `AppModel.reload()` 会默认打开 `Application Support/com.slade2.Lingoholism.v1/user.sqlite`；`UserStore(url:)` 自动运行迁移。由于没有启动前备份或 schema 记录，无法核对启动时是否从旧版本迁移，也没有可比较的迁移前行数。之后没有直接打开、复制或迁移 live 库，亦未尝试恢复/回滚。

因此词汇、复习事件、播放进度的真实库行数保留，以及真实旧词进入快照并合并，均未验证。后续若要重做，必须先确认 live 库状态并在启动任何分支 App 前制作一致副本。

## 第 5 步：凭据隔离（需求 10）

- 静态代码核查通过：`R2SyncTransport` 只接收 `R2Configuration`、R2 Access Key ID 和 Secret Access Key；不接收 DeepSeek key。
- `SyncSnapshot.validated()` 对词汇、播放进度、复习事件分别限制为白名单列，并校验 key、时间戳和 `r2:` 前缀等约束。污染字段拒绝回传测试通过。
- 真实同步没有成功，故真实 `R2Sync` 日志与上传快照的无凭据检查**未执行**。本轮 `R2Sync` 类别没有捕获到日志记录。
- 按开发轮自述：R2 与 DeepSeek 三项凭据仍编在同一 Keychain 记录；`syncNow` 读取整个 `ServiceSecrets`，其中 DeepSeek key 同时进入内存，但只把两项 R2 值传给 transport，不传输、不写日志、不进入同步快照。此状态仍属部分实现；是否接受或另开轮拆分 Keychain，由用户决定。

## 第 6 步：失败可查与污染快照

- 本机冲突输方与赢家快照写入 `sync_conflicts` 的代码路径由 `testConflictWinnerAndAudit` 覆盖，5 项定向同步测试全通过；真实冲突未制造。
- 污染远端快照拒绝写回/回传的合成测试通过；真实 R2 路径未执行。
- App 启动界面显示 Keychain 读取失败，但没有完成 `syncNow` 失败流程；系统日志查询未找到 `R2Sync` 类别记录。因此不能把本轮记作真实同步失败可查验收通过。

## 第 7 步：GUI 与改动范围

- Mac 分支构建能打开并显示首页；首页有 Keychain 错误文字，无重试弹窗。设置页按钮、状态提示更新与约 4 秒消失行为未能复核，因为 CUA 对该窗口操作返回 `noWindowsAvailable`。
- 当前机器没有任何 iOS Simulator runtime/device；因此 iOS 设置页 GUI smoke 未执行。真实断网/重连和真机观感留给用户终验。
- `git diff 55ccc30..HEAD` 的 17 个文件与开发轮交付记录对应。没有 `PlayerView`、字幕解析或字幕视图文件；播放页与字幕代码未改。
- 分支 App 启动会自动打开默认用户数据库；这项风险见第 4 步。没有对 live 库做手工迁移或回滚。

## 用户终验清单：iPhone 17 Pro

1. 在 Mac 与 iPhone 17 Pro 安装同一分支构建；确认 Mac 和 iPhone 的 R2 Keychain 授权与同步状态均正常。
2. Mac 新增一个词并点“立即同步”；在 R2 确认出现 `sync/mac.json`，再让 iPhone 同步，确认该词出现。
3. 在 iPhone 修改该词星标并同步；让 Mac 同步，确认星标一致。
4. 在 iPhone 开启飞行模式后编辑一个词；恢复网络并触发同步，确认 Mac 收到离线期间的修改。
5. 在一端删除测试词并同步；另一端同步后确认该词消失。
6. R2 核对只新增/更新 `sync/mac.json` 与 `sync/ios.json`，`library.json`、`library.backup.json` 和媒体对象没有变化。

## 遗留问题

1. **live 数据风险**：App 启动前未备份 `user.sqlite`；可能已自动运行 schema 6 迁移，启动前版本无法证明。
2. **真实同步未完成**：Keychain `-25291` 且 CUA 无法点击设置页；两端快照、冲突、真实失败日志及真实污染快照拒绝路径未验。
3. **iOS XCTest/UI 测试未执行**：本机没有 Simulator runtime/device；仅编译成功。
4. **需求 10 部分实现**：DeepSeek key 随组合 Keychain 记录一并读入内存；是否接受由用户决定。
5. 断网/重连、iPhone 17 Pro 观感与双端真实合并需按用户终验清单完成。

没有合并、推送或建 PR；等待用户终验。
