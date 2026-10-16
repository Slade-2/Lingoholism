# 构建产物清理 · 2026-10-16

分支 codex/m3-player；功能代码基于24d2980。仅本项目build/及项目DerivedData构建产物与文档。

## 清理前盘点

修改时间为bundle目录mtime（复制可能保留旧时间），时区America/New_York。

| 完整路径 | 修改时间 | 处理 |
|---|---|---|
| /Users/yuming/Documents/Codex/macos/Lingoholism/build/DerivedData/Build/Products/Debug/Lingoholism.app | 2026-10-15T23:27:20-04:00 | 删除旧构建 |
| /Users/yuming/Documents/Codex/macos/Lingoholism/build/LingoHitQA.app | 2026-10-16T00:01:03-04:00 | 删除旧构建 |
| /Users/yuming/Documents/Codex/macos/Lingoholism/build/Lingoholism-M1-Fixes.app | 2026-10-15T23:27:20-04:00 | 删除旧构建 |
| /Users/yuming/Documents/Codex/macos/Lingoholism/build/Lingoholism-M1.app | 2026-10-15T23:27:20-04:00 | 删除旧构建 |
| /Users/yuming/Documents/Codex/macos/Lingoholism/build/Lingoholism-M2-Focus.app | 2026-10-15T23:27:20-04:00 | 删除旧构建 |
| /Users/yuming/Documents/Codex/macos/Lingoholism/build/Lingoholism-M2.app | 2026-10-15T23:27:20-04:00 | 删除旧构建 |
| /Users/yuming/Documents/Codex/macos/Lingoholism/build/Lingoholism-M3.app | 2026-10-15T23:27:20-04:00 | 删除旧构建 |
| /Users/yuming/Documents/Codex/macos/Lingoholism/build/M2Release/Build/Products/Release/Lingoholism.app | 2026-10-16T00:38:41-04:00 | 删除旧构建 |
| /Users/yuming/Documents/Codex/macos/Lingoholism/build/M3Release/Build/Products/Release/Lingoholism.app | 2026-10-16T01:23:08-04:00 | 删除旧构建 |
| /Users/yuming/Documents/Codex/macos/Lingoholism/build/ReleaseFix/Build/Products/Release/Lingoholism.app | 2026-10-16T00:00:18-04:00 | 删除旧构建 |
| /Users/yuming/Documents/Codex/macos/Lingoholism/build/iOSManual/Debug-iphonesimulator/LingoholismiOS.app | 2026-10-16T01:34:21-04:00 | 删除旧构建 |


## 结果与验证

- 上表11个旧bundle均已删除（含macOS各Debug/Release中间产物、里程碑副本、QA壳与iOS Simulator产物）。仅删除bundle，没有清空整个build或DerivedData，保留其余编译缓存、日志和符号文件。
- 从当前codex/m3-player、功能提交24d2980，用既有Debug arm64/ad-hoc方式重新构建：`xcodebuild -project Lingoholism.xcodeproj -scheme LingoholismMac -configuration Debug -destination 'platform=macOS,arch=arm64' -derivedDataPath build/DerivedData CODE_SIGN_IDENTITY=- build`，BUILD SUCCEEDED。
- 构建成功后复制到固定入口再删除中间bundle；固定入口`codesign --verify --deep --strict`通过，Mach-O arm64、内置词典存在。
- 清理后递归盘点本项目build/和DerivedData，仅剩 **/Users/yuming/Documents/Codex/macos/Lingoholism/build/Lingoholism.app**。原生UI已启动此入口并显示首页，未开始播放或修改数据。
- 已建立build/QA/供未来QA专用App使用，当前为空。无归属不明bundle。
- /Applications、用户安装的旧版彩色LINGO App、R2-Tools、设计包及功能代码均未修改。清理脚本未操作Keychain/用户数据库，也没有重置Dock或Launchpad。
- 本轮仅构建产物与文档，不重跑功能测试；M3的18项测试结果仍见原交付记录，不能视为本轮重新运行。

## 固定交付规则

以后每轮只交付build/Lingoholism.app，禁止里程碑后缀副本。先在项目DerivedData完成构建和签名验证，再整体替换固定bundle（不要将新旧bundle合并残留资源），最后删除本轮生成的其他正式App中间bundle。QA专用App仅放build/QA/，不能与正式入口混放；iOS只编译验收，不保留可发现的App产物副本。历史报告保留当时路径，已删除的历史App链接不再有效，当前入口以README为准。

Launchpad/系统应用列表可能延迟刷新，甚至需要重启后才移除旧图标。本轮只确认磁盘bundle清理与固定入口启动，**未验证Launchpad已即时干净**。
