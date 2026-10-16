# Lingoholism Mac v1

原生 SwiftUI macOS 14+ App；本地优先、无后端。当前仅 M1：工程、设计系统、双 SQLite 数据层、ECDICT 查询、页面骨架及设置。iOS 17+ target 只有启动壳。

## 构建与启动

需要 Xcode 26.5（本轮验证版本）、Swift、Python 3 标准库。不需要第三方 Swift 包。

```sh
python3 Tools/build_dictionary.py
python3 Tools/generate_tokens.py
python3 Tools/generate_project.py
swift test
xcodebuild -project Lingoholism.xcodeproj -scheme LingoholismMac -configuration Debug -destination 'platform=macOS,arch=arm64' -derivedDataPath build/DerivedData CODE_SIGN_IDENTITY=- build
open build/DerivedData/Build/Products/Debug/Lingoholism.app
```

也可打开 `Lingoholism.xcodeproj`，选择 `LingoholismMac`。词典构建是首次构建前置步骤，数据库约 80 MB，包含 770,611 条词条；不进 Git。App 内置该只读库，运行时不下载词典，不依赖旧数据库。下载源固定 commit 和 SHA-256 见 `Resources/dictionary-manifest.json`；版权声明随 App 分发。

iOS SDK 已安装、runtime 未安装的本机上，可通过直接 target 编译空壳（无法启动模拟器）：

```sh
xcodebuild -project Lingoholism.xcodeproj -target LingoholismiOS -sdk iphonesimulator -configuration Debug SYMROOT=build/iOSManual CODE_SIGNING_ALLOWED=NO ARCHS=arm64 build
```

## 数据与隐私

用户库位于沙盒 Application Support 下的 `com.slade2.Lingoholism.v1/user.sqlite`；不读取旧 App 数据。R2 的 Endpoint、Bucket 和非密钥偏好存 SQLite；Access Key ID、Secret Access Key、DeepSeek API Key 仅存 Keychain 的 `com.slade2.lingoholism.mac.v1` 命名空间。表单不回显保存过的密钥，留空保留，清除操作可单独执行。

设置中的 R2 测试仅 GET `library.json`；DeepSeek 测试仅 GET `/models` 并核对 `deepseek-flash`。App 仅访问用户配置的 HTTPS R2 Endpoint 和 `api.deepseek.com`，禁用 HTTP 重定向、持久 URL 缓存和 Cookie，不记录密钥、签名 URL 或服务响应正文。开发时的 GitHub / ECDICT 下载不属于 App 运行时网络。

`R2-Tools/` 是独立工具，始终忽略；设计包只作为 Git 中的参考，不属于 App bundle。

## 视觉检查与范围

六个常规侧栏入口；顶部「M1 视图检查」可访问全部 9 个骨架视图。播放、真实导入、锚定点词、语境解释、收藏、SRS 等留到相应里程碑；界面明确显示阶段，不伪造内容或统计。

```sh
swift run LingoVisualQA --output QA/M1
```

截图工具复用实际 SwiftUI 页面与 NSWindow，在隔离空用户库上运行，并注入真实只读 ECDICT 库；不读取 Keychain、不联网、不读取真实用户数据。截图是原生内容区的 Retina 2× 图像，不含系统标题栏。详细验收结果和全量原型对照见 [M1 交付报告](Docs/M1-Delivery.md)。
