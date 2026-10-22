# Lingoholism Mac v1

当前唯一测试入口：[build/Lingoholism.app](/Users/yuming/Documents/Codex/macos/Lingoholism/build/Lingoholism.app)。旧里程碑App已清理；QA专用App仅放build/QA/。构建后整体替换固定入口并清理其他正式App中间产物，详见[清理记录](Docs/Build-Cleanup.md)。

原生 SwiftUI macOS 14+ App；本地优先、无后端。当前 M5：包含 R2/本地媒体、共用播放器、双语字幕、ECDICT/语境查词、生词本与间隔重复复习。iOS 17+ 的 I2 在五 Tab、沙盒导入和独立 Keychain 上接入共享播放核心、字幕查词 Sheet、笔记、后台音频/锁屏控制与 R2 自动缓存。词汇管理/四档复习 UI 属 I3，sync/ 同步属 I4。

## 构建与启动

需要 Xcode 26.5（本轮验证版本）、Swift、Python 3 标准库。不需要第三方 Swift 包。

```sh
python3 Tools/build_dictionary.py
python3 Tools/generate_tokens.py
python3 Tools/generate_project.py
swift test
Tools/build_app.sh Debug
open build/Lingoholism.app
```

也可打开 `Lingoholism.xcodeproj`，选择 `LingoholismMac`。词典构建是首次构建前置步骤，数据库约 80 MB，包含 770,611 条词条；不进 Git。App 内置该只读库，运行时不下载词典，不依赖旧数据库。下载源固定 commit 和 SHA-256 见 `Resources/dictionary-manifest.json`；版权声明随 App 分发。

iOS 打开同一 `Lingoholism.xcodeproj`，选择 `LingoholismiOS` scheme。免费个人团队安装、验证范围与未验证项见 [I2 交付报告](Docs/I2-Delivery.md)。使用已安装的匹配 runtime 和 iPhone 17 Pro 模拟器：

```sh
python3 Tools/generate_ios_tokens.py
python3 Tools/generate_project.py
xcodebuild -project Lingoholism.xcodeproj -scheme LingoholismiOS -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=latest' -derivedDataPath build/iOSSimulator build
xcodebuild -project Lingoholism.xcodeproj -scheme LingoholismiOS -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=latest' -derivedDataPath build/iOSSimulator -parallel-testing-enabled NO -only-testing:LingoholismiOSTests test
```

iOS 使用 `Resources/iOSAssets.xcassets` 内的 AppIcon，来自相同 `.icns`，可用 `python3 Tools/generate_ios_icons.py` 重建；不包含设计稿图片或示例媒体。iOS 颜色由 Mac token 源生成，几何参数来自 iOS 包。仅 iPhone、浅色，最低 iOS 17。无独立视觉稿的播放器状态/全屏/笔记/设置按行为规格和 token 实现，尚待 Muse 点验。

iOS 媒体缓存位于 Caches/LingoholismMedia，以来源隔离 media ID 的 SHA256 为文件键；完整缓存本地播放，部分缓存 Range 续存，默认 2 GiB、LRU 淘汰。索引/字幕/封面保留在 Application Support/Lingoholism/ContentCache，不参与媒体淘汰。凭据仅存 iOS Keychain 的 com.slade2.lingoholism.ios.v1，不与 Mac 互通。

## 数据与隐私

用户库位于沙盒 Application Support 下的 `com.slade2.Lingoholism.v1/user.sqlite`；不读取旧 App 数据。R2 的 Endpoint、Bucket 和非密钥偏好存 SQLite；Access Key ID、Secret Access Key、DeepSeek API Key 仅存 Keychain 的 `com.slade2.lingoholism.mac.v1` 命名空间。表单不回显保存过的密钥，留空保留，清除操作可单独执行。

设置中的 R2 测试仅 GET `library.json`；DeepSeek 测试仅 GET `/models` 并核对 `deepseek-flash`。App 仅访问用户配置的 HTTPS R2 Endpoint 和 `api.deepseek.com`，禁用 HTTP 重定向、持久 URL 缓存和 Cookie，不记录密钥、签名 URL 或服务响应正文。开发时的 GitHub / ECDICT 下载不属于 App 运行时网络。

`R2-Tools/` 是独立工具，始终忽略；设计包只作为 Git 中的参考，不属于 App bundle。

## 视觉检查与范围

六个常规侧栏入口；Debug 启动时显式传 --show-m1-views 才显示视图检查菜单，Release 编译排除该菜单。锚定点词、语境解释、收藏与 SRS 均使用本地真实数据；不伪造内容或统计。

```sh
swift run LingoVisualQA --output QA/M1
```

截图工具复用实际 SwiftUI 页面与 NSWindow，在隔离空用户库上运行，并注入真实只读 ECDICT 库；不读取 Keychain、不联网、不读取真实用户数据。截图为原生窗口的 Retina 2× 图像，包含系统原生交通灯。详细验收结果和全量原型对照见 [M1 交付报告](Docs/M1-Delivery.md)。

## M2 内容源

M2 增加 R2 索引/封面/字幕缓存与回退、真实媒体仓储、本地引用导入与目录授权、管理操作、媒体搜索。M2本身未实现播放，M3接入共用AVPlayer。真实素材截图不进 Git，保存在本机 `QA/Captures/M2/`；详细证据及待复测项见 [M2 交付报告](Docs/M2-Delivery.md)。


## M3 播放器

视频/音频共用单一AVPlayer、字幕时间轴、控制条和进度；切页暂停保存，返回或重启从记录位置恢复。支持独立双字幕开关、手动滚动后回到当前句、时间码笔记。实际学习时间按播放墙钟累计，不计seek/暂停/缓冲。

[交付及实测记录](Docs/M3-Delivery.md)。真实素材截图仍只在本机被忽略目录。QA 默认隔离且不联网；显式 `--source-dir` / `--app-cache` 可读用户授权素材与本App缓存；`--refresh-r2` / `--player-check` 会读取本App Keychain并连接用户配置的R2，只用于获授权的真实验收；`--endurance` 显式启用10分钟真实播放。


## 固定代码签名

交付只能运行 `Tools/build_app.sh Debug`（或 `Release`）；在Xcode构建阶段使用现有 `R2-Tools Dev` 固定证书签名，随后校验签名及证书指纹，整体替换 `build/Lingoholism.app`。运行中的固定App需先退出。禁止ad-hoc交付，不允许身份缺失时回退；证书详细信息写入被忽略的 `build/signing-info.txt`。

新固定身份第一次访问旧Keychain条目时，用户仍需在系统提示中“始终允许”。此流程不修改访问控制、不迁移密钥、不关闭系统校验。[签名交付记录](Docs/Stable-Signing.md)


## M4 查词链

字幕英文点词共用本地ECDICT、独立DeepSeek语境解释、原句缓存与幂等生词保存；完整词卡默认暂停，关闭后按打开前状态恢复，手动操作优先；设置关闭则不干预。悬浮小卡纯本地，并与点击共用暂停/恢复会话；连续换词与升级点击保持原始状态。本轮新增真实AI缓存复核，悬浮接续变更及未验收项见[修复轮2记录](Docs/M4-Fix2-Delivery.md)。真实AI复核详见[M4修复轮1记录](Docs/M4-Fix1-Delivery.md)。


## M5 词汇本与复习

词汇本支持词条/词形/释义搜索（200ms debounce）、星标、二次确认删除和词典手动添加。原声回放复用共用播放器，定位保存的时间范围并在句末暂停。复习从真实到期队列读取，先揭示后评分，评分和今日事件在同一事务保存。四档预计间隔由 SRSScheduler 按当前 interval/ease/repetitions/lapses 计算；Again 为短间隔重学，其余按表现增长。

正式图标来源 Resources/Lingoholism.icns，macOS 使用明确 Info.plist 固定图标与版本信息。交付与 QA 的限制见 [M5 报告](Docs/M5-Delivery.md) 和 [QA 逐项结果](Docs/M5-QA-Checklist.md)。
