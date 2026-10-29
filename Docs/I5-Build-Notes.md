# I5 构建与版本说明

## 版本与目标

- Mac：`0.1.0 (1)`，Bundle ID `com.slade2.lingoholism.mac.v1`，最低 macOS `14.0`，Release `arm64`，固定签名身份 **R2-Tools Dev**。输出：`build/Lingoholism.app`。
- iOS：`0.1.0 (1)`，Bundle ID `com.slade2.lingoholism.ios.v1`，最低 iOS `17.0`，iPhone only（Targeted Device Family `1`），浅色界面。I5 设备 Release 检查使用 generic iOS、`CODE_SIGNING_ALLOWED=NO`；真机安装由用户自己的 Xcode Personal Team 自动签名。
- 工具链：Xcode `27.1`（Build `27A9275`），Mac `27.0.1`，矩阵/ hosted 测试运行 iOS `26.5`。

## 构建与回归结果

| 项目 | 命令/配置 | 结果与证据 |
|---|---|---|
| Mac Release | `Tools/build_app.sh Release`，arm64，签名身份 R2-Tools Dev | BUILD SUCCEEDED；签名校验通过。`build/QA/I5-QA/Logs/mac-release-build.log`、`build/signing-info.txt` |
| Mac 全量测试 | `swift test` | 136 tests，0 failures：MacLookupTests 44 + LingoCoreTests 92。Keychain round-trip 运行在 `build/QA/I5-QA/Keychain/I5-tests.keychain-db` 临时测试钥匙串中；跑完已删除临时钥匙串并恢复原默认钥匙串与搜索列表。`build/QA/I5-QA/Logs/mac-full-tests.log`、`keychain-before.txt`、`keychain-after.txt` |
| iOS Release 设备构建 | `xcodebuild ... -configuration Release -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build` | BUILD SUCCEEDED。`build/QA/I5-QA/Logs/ios-release-device-build.log` |
| iOS 全量 hosted 回归 | `xcodebuild ... -configuration Debug -destination id=93894C3F-DEED-488C-85E9-5602C99ED787 -parallel-testing-enabled NO test` | 100 hosted tests + 2 UI tests，0 failures；专用模拟器“Lingoholism测试机”，iOS 26.5。`build/QA/I5-QA/Logs/ios-full-tests.log`、`build/QA/I5-QA/Regression-iOS-Final.xcresult` |
| I5 状态矩阵与大字号 | 4 个隔离 UI 测试；SE 另跑最大 Dynamic Type | 主矩阵 4/4、SE Dynamic Type 1/1、iPhone 17 Pro Dynamic Type 1/1 均通过。`build/QA/I5-QA/Logs/matrix-final2.log`、`matrix-iphone17-dynamic-fixed3.log`、`matrix-se-dynamic-fixed.log`；截图见 `build/QA/I5-QA/Matrix/` |

设备构建检查没有对真机签名或安装。iOS 最低版本虽设为 17.0，本轮没有 iOS 17 真机，最低系统门槛仍未验。
