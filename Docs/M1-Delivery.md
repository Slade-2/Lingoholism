# M1 交付报告

日期：2026-10-15（America/New_York）。本轮为 M1 代码交付；真实服务验收尚未通过，等待用户实测和 Muse 审计，停止后续里程碑开发。

## 完成了什么

- 仓库：[Slade-2/Lingoholism](https://github.com/Slade-2/Lingoholism)，**PRIVATE**。`gh auth status` 确认活跃账号 Slade-2；创建前仓库不存在。
- `main` 基线：`1e46131`，仅 `.gitignore` 与完整设计参考包，已推送。设计包约 5 MB，没有超大文件取舍；`.DS_Store` 被忽略。
- 当前功能分支：`codex/m1-foundation`。仅在此分支提交与推送；未建 PR、未合并、未继续推送 main。
- `R2-Tools/` 在首次 `git add` 前已被忽略，`git ls-files R2-Tools` 始终为空。设计包与 R2-Tools 内容均未修改。
- 新建 `Lingoholism.xcodeproj`：SwiftUI macOS 14+ App，iOS 17+ 空启动壳，共享本地 Swift Package `LingoCore`。无第三方 Swift 依赖。
- 从 `design-tokens.json` 生成颜色、字阶、尺寸、间距、圆角、动效常量；侧栏 212 pt、Toolbar 64 pt、学习栏 320 pt、词典检查卡 314 pt。SF 系统字体、固定浅色，无影视素材或字体文件打包。
- 9 个视图骨架和导航；六个正式侧栏入口、顶部 M1 视图检查入口。共用按钮、Chip、SearchField、MediaCard 和 empty/loading/error/offline 组件。真实空仓储与测试 fixture 分离；学习统计从用户库读取。
- SQLite 双库分离。用户库有 local_media、playback_progress、playback_daily、vocabulary、ai_cache、notes、settings；各表有 UUID 主键与 created_at/updated_at；生词有 lemma 唯一约束与来源、时间码、SRS 字段；SQL 参数绑定、事务、WAL。
- ECDICT 固定源 commit `bc015ed2e24a7abef49fc6dbbb7fe32c1dadaf8b`，770,611 条，约 80 MB。CSV SHA-256 校验、可复现生成、只读打开；原词、exchange 还原、最长连续短语查询。版权原文随 App 分发并在关于页可读。
- 设置页五个分组：R2、DeepSeek、播放与字幕、学习与发音、关于。非密钥设置存 SQLite；三类密钥仅存 Keychain，不回显，支持保留/替换/清除。
- R2 连接测试真正生成 GET SigV4 URL 并读取 library.json，校验版本与重复 ID；只读接口无 PUT/DELETE。DeepSeek 连接测试真正 GET `/models`，检查固定 `deepseek-flash` 的访问权限。
- 网络采用 ephemeral session、禁止重定向、关闭持久 URL 缓存与 Cookie，错误不包含响应正文或签名 URL。没有网络日志、SDK 或埋点。
- 内容源、AI 语境解释、播放、学习策略、SRS 与付费判断接口已留位；自用版统一默认解锁。

## 原型与双尺寸截图

下表覆盖全部 9 个视图。截图来自复用真实页面的 NSWindow/NSHostingView QA 工具，使用隔离空用户库和真实只读词典，不读取 Keychain、不联网。尺寸指**内容区逻辑 pt**，Retina PNG 为 2720×1680 / 2200×1400，不含系统标题栏。实际 App 的原生标题栏与交通灯已在启动走查中确认，未自绘。

| 视图 | 原型图 | 1360×840 | 1100×700 | 对照结果 |
|---|---|---|---|---|
| L-01 首页 | [原型](../Lingoholism_Mac_UI_Package/Lingoholism_01_Home.png) | [截图](../QA/M1/L-01-home-1360x840.png) | [截图](../QA/M1/L-01-home-1100x700.png) | 欢迎区、chips、继续学习、本周榜单、统计顺序保留；真实空态替代影视卡片 |
| L-02 资料库 | [原型](../Lingoholism_Mac_UI_Package/Lingoholism_02_Library.png) | [截图](../QA/M1/L-02-library-1360x840.png) | [截图](../QA/M1/L-02-library-1100x700.png) | 标题、筛选、R2 状态、内容区保留；导入标明后续里程碑 |
| L-03 播客 | [原型](../Lingoholism_Mac_UI_Package/Lingoholism_03_Podcasts.png) | [截图](../QA/M1/L-03-podcasts-1360x840.png) | [截图](../QA/M1/L-03-podcasts-1100x700.png) | 主推横卡与音频列表构图保留，主推为最近在听，无 RSS |
| L-04 视频学习 | [原型](../Lingoholism_Mac_UI_Package/Lingoholism_04_Video_Player.png) | [截图](../QA/M1/L-04-video-1360x840.png) | [截图](../QA/M1/L-04-video-1100x700.png) | 左舞台与字幕区、右 320pt 学习栏；影院模式可切换布局 |
| L-05 单词弹窗骨架 | [原型](../Lingoholism_Mac_UI_Package/Lingoholism_05_Word_Popup.png) | [截图](../QA/M1/L-05-word-1360x840.png) | [截图](../QA/M1/L-05-word-1100x700.png) | 314pt 词典检查卡可真实查询；锚定字幕、状态机与收藏不计入 M1 已实现 |
| L-06 播客播放 | [原型](../Lingoholism_Mac_UI_Package/Lingoholism_06_Podcast_Player.png) | [截图](../QA/M1/L-06-audio-1360x840.png) | [截图](../QA/M1/L-06-audio-1100x700.png) | 左 230pt 占位封面/信息与右字幕区 |
| L-07 词汇本 | [原型](../Lingoholism_Mac_UI_Package/Lingoholism_07_Vocabulary.png) | [截图](../QA/M1/L-07-vocabulary-1360x840.png) | [截图](../QA/M1/L-07-vocabulary-1100x700.png) | 筛选、搜索、表格、302pt 预览栏，实际计数为零 |
| L-08 复习 | [原型](../Lingoholism_Mac_UI_Package/Lingoholism_08_Review.png) | [截图](../QA/M1/L-08-review-1360x840.png) | [截图](../QA/M1/L-08-review-1100x700.png) | 保留标题与进度位置，空队列显示去学习，未伪造复习卡 |
| L-09 设置 | [原型](../Lingoholism_Mac_UI_Package/Lingoholism_09_Settings.png) | [截图](../QA/M1/L-09-settings-1360x840.png) | [截图](../QA/M1/L-09-settings-1100x700.png) | 分组行、边框、字体与开关形式保持；按主提示词扩展为五组 |

长页面补充：

- 首页底部：[1360](../QA/M1/L-01-home-1360x840-bottom.png) / [1100](../QA/M1/L-01-home-1100x700-bottom.png)。
- 设置中部：[1360](../QA/M1/L-09-settings-1360x840-middle.png) / [1100](../QA/M1/L-09-settings-1100x700-middle.png)。
- 设置底部：[1360](../QA/M1/L-09-settings-1360x840-bottom.png) / [1100](../QA/M1/L-09-settings-1100x700-bottom.png)。
- 全页总览：[1360](../QA/M1/Overview-1360x840.jpg) / [1100](../QA/M1/Overview-1100x700.jpg)。

## 自测清单与结果

| 检查 | 结果与证据 |
|---|---|
| 核心单元测试 | `swift test`：**12 tests，0 failures**，见 [测试结果](../QA/M1/tests.txt) |
| 词典原词/还原/短语 | run → run，Ran, → run，babies → baby，figure out 优先于 figure，点击短语第二词仍命中；不存在词返回 nil；只读库写入被拒绝 |
| 真实 App 词典查询 | GUI 中输入 ran 显示 run，中英释义；figure out 显示真实中文释义，未提供字段明确缺失 |
| 可复现词典 | 两次 SQLite SHA-256 同为 `ff3081ee001b260f75daaf95bf0f6f29de767b83fac19a87b4148b509bfe7a5d` |
| SRT | BOM、CRLF、多行、逗号/点毫秒、两段/三段时间、缺中文、非法/反向时间通过 |
| library.json | 真实契约解码、缺可选字幕/封面、非法类型、版本、重复 ID 检查通过 |
| 数据库 | 全表/时间戳/UUID、设置 upsert、重开数据库保留、密钥键拒写、绑定注入文本、事务回滚通过 |
| 统计 | 同日跨媒体秒数聚合、周边界、七日序列、连续天数、今日未学习但昨日连续、全空零值通过 |
| Keychain | 独立随机测试 service 中非真实凭据保存、重建 store 后读取、更新保留其他字段；测试后删除独立记录。**不等同于真实服务凭据重启实测** |
| R2 签名 | 参数编码、固定时间、expiry、独立 Python HMAC 参考签名断言、HTTP/嵌入凭据/查询 URL 拒绝、无 Key 拒绝通过 |
| macOS 构建 | Xcode 26.5 / arm64 / macOS 14 deployment，`BUILD SUCCEEDED`；ad-hoc 沙盒 App 可启动 |
| iOS target 编译 | 直接 target + iphonesimulator SDK + arm64，`BUILD SUCCEEDED`；无 runtime，未启动 |
| 页面导航与尺寸 | 9 路由截图完成，18 张基本图 + 6 张长页补充；全量尺寸校验通过，无主要骨架截断 |
| 偏好重启 | 真实 GUI 将英文字幕关掉，退出重开后仍关；验证后恢复默认开 |
| ⌘K / Esc | 真实 GUI 中打开搜索并自动聚焦输入框，Esc 关闭；无结果空态存在 |
| 可访问性/动效 | AX 树可发现页面控件、标签与选择态；无自绘交通灯；无常驻自定义动画；固定浅色；未实际开启 VoiceOver 朗读或完成系统级性能测量 |
| Git 排除 | 基线及本轮 `git ls-files R2-Tools` 为空；设计包相对基线无 diff；新文件无用户库、生成词典、密钥、presigned URL |
| R2 / DeepSeek 真实连接 | **未验证**：用户明确选择“稍后由我在 App 中实测；本轮记录为未验证”。未使用其他 App 的凭据，未编造成功结果 |

## 未完成 / 已知问题

- M1 完整服务验收仍需用户提供配置并实测 R2 条目数、DeepSeek 模型校验与真实密钥重启保留；当前只确认实现、无 Key 路径与独立 Keychain 测试。
- 只做 M1：AVPlayer、导入/重定位、R2 索引缓存/刷新/过期回退、字幕同步、锚定弹窗/TTS、语境 Chat Completions、收藏/笔记写入、SRS 评分等未实现，不开放伪按钮。设置中的播放偏好已真实保存与共享，实际媒体行为在播放里程碑消费这些偏好。
- SRS 仅接口，**SRS 算法测试尚无**；播放进度本轮只建表，**真实播放记录与统计累计尚未实测**。这些测试随相应里程碑实现，不用假算法提前满足覆盖率。
- ECDICT 有真实字段缺失（figure out 缺音标、独立词性和英文释义）；只在源释义明确出现 n./vi./vt. 等标签时提取词性，其他缺失字段不补造。最长短语当前为连续 token 匹配，分离短语如 figure it out 留待字幕语境里程碑处理。
- HTML 原型的 `file://` 打开被浏览器 URL 安全策略拒绝，已静态读交互代码；**未完成全交互浏览器走查**，未绕过策略。
- 本机没有 iOS Simulator runtime，scheme 的 destination 解析受阻；用直接 target 验证编译，未在 iOS 真机/模拟器启动。
- 尚未验证 Intel 实机、macOS 14 实机、Stage Manager、全屏、VoiceOver 朗读、IME 组合键、性能及所有网络错误边界。
- 当前为开发用 ad-hoc 构建，未配置 Developer ID / notarization。未覆盖 `/Applications/Lingoholism.app`，新 App 产物在本项目 build 目录。

## 冲突裁决

1. 真实数据高于原型演示：空仓储显示零/空态，不显示 126、24、68%、12 天，不使用 sample-data 作为业务源。
2. 授权素材高于构图样例：保留构图与 tokens，影视封面/剧照仅保留在设计参考目录，不进入 App bundle。
3. 功能定义高于原型交互：不实现 RSS、自动下一句/精听开关；R2/DeepSeek 设置按主提示词新增；本周榜单口径为用户真实播放时长。
4. M1 范围高于完整产品终态：页面是骨架；播放器、弹窗完整状态机、AI 解释、复习算法仅留边界接口，不提前实现。设置的播放偏好本轮持久化，后续播放接入后产生媒体效果。
5. 凭据与安全策略高于“验收成功”措辞：没有真实凭据时记录未验证；浏览器策略拒绝时记录无法走查，不借道绕过。

参考依据：[ECDICT 原仓库](https://github.com/skywind3000/ECDICT)、[DeepSeek Models 官方协议](https://api-docs.deepseek.com/api/list-models/)、项目内 Handoff 与用户主提示词。
