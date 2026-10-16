# 项目协作记录

## 2026-10-15 · M1 工程与基础层

- 按用户顺序读取 Handoff、Tokens、Brief、QA 与 sample，逐张查看 9 张原型图和 Overview；HTML 安全策略拒绝 file://，只做静态代码审查，未绕过。
- 确认 gh 活跃账号 Slade-2；新建私有 Lingoholism 仓库。首次 add 之前写入 R2-Tools 排除与密钥/数据库/cache 排除；main 基线 1e46131 推送后切到 codex/m1-foundation。设计包、R2-Tools 未改；没有 PR/合并。
- 实现 Swift Package 共享核心、原生 macOS / iOS 壳、JSON token 生成器、9 视图空态骨架与导航、设置持久化、独立 Keychain、只读 R2 SigV4 GET / DeepSeek GET models。
- 实现全量用户表、ECDICT 固定源与 checksum 构建/只读查询，保留 MIT 版权。查词支持原词、exchange 和最长连续短语；字段缺失不造数据。
- 实现独立 NSWindow 视觉 QA 工具，隔离用户库且不读 Keychain；24 张截图（两尺寸九视图与长页补充）及原型对照表。
- 错误与处理：Debug App 默认同时编 Intel 而 Package 仅 active arch，设置 Debug ONLY_ACTIVE_ARCH 后通过；LibraryItem 与 SwiftUI 同名，限定 LingoCore.LibraryItem；截图窗口被 intrinsic size 撑大，QA hosting sizingOptions 置空并断言逻辑尺寸后通过；系统 Python 无 Pillow，使用 Codex 捆绑 runtime 生成总览；iOS scheme 因缺 runtime 无 destination，直接 target + 已有 SDK 编译通过；首次 swift test 尚无测试，补齐核心测试后通过。
- 验证：12 XCTest / 0 failures；macOS arm64 与 iOS Simulator arm64 target 构建成功；词典两次数据库 SHA-256 相同；真实 App 可启动，ran/figure out 查询成功，字幕偏好重启保留，⌘K 聚焦与 Esc 关闭通过。详细证据见 Docs/M1-Delivery.md。
- 用户选择稍后自行配置服务：R2 与 DeepSeek 真实请求成功结果、真实密钥重启保留未验证。不读取旧 App / R2-Tools 密钥或数据。
- 只交付 M1，不提前做 AVPlayer/导入/AI解释/SRS 等；等待用户实测与 Muse 审计后继续。SRS 算法、真机/Intel/VoiceOver/IME/性能等尚未验证，见交付报告。
- 交付前修正错误隔离：Keychain 拒绝读取或词典打开失败时只显示对应错误，不阻塞已打开的用户数据库与其他页面。
