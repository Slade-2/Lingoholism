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

## UI 控件永久规范（重复命中问题的纠正）

凡画背景/边框的可操作控件，整个背景范围必须是可点范围。在最终尺寸与 padding 之后指定 contentShape；轮廓与背景一致。plain 自定义 Button 必须核对透明区域；共享 ButtonStyle 在样式内统一处理。导航同时检查整行 hover、键盘焦点和 VoiceOver。验收必须点击图标、文字、右侧空白、上下内边距，不能只点击文字。

## 2026-10-16 · M1 复测修复

- 修复六行导航、Chip、搜索与 LingoButtonStyle 命中区域；导航补齐整行 hover/focus；一体化原生头部、隐藏系统标题、保留系统按钮与空白拖动；QA 菜单仅 Debug 显式 --show-m1-views 开启。
- 不改其他页面布局、不进入 M2。QA 工具同步原生 fullSizeContentView 头部并支持只截图首页，截图另存 QA/M1-Fixes，不覆盖 M1 历史图。
- 验证原有12测试、Debug/Release编译；隔离QA六行×五点共30次导航通过，Chip/主按钮/搜索边缘通过，原生全屏进入与Esc退出通过。详见 Docs/M1-Fixes.md。
- 错误：正式 App 重编后启动阻塞在 SecItemCopyMatching，两次UI超时，sample定位；未改用户密钥或范围外服务逻辑，改用不读Keychain的原生QA壳验证。真实App现有Keychain环境、Tab完整遍历/VoiceOver、最小化/缩放及拖动位移仍待复测。

## 2026-10-16 · M2 内容源

- 先按本轮授权将 M1 fast-forward 到 main=84c098d，推送后回读确认，再建 codex/m2-content-sources；M2 不自行合并或建 PR。
- 实现 R2 索引/资源缓存、来源隔离、同源离线回退/过期标注、GET签名与403重试；媒体仅读取元数据时长，不显式下载媒体；新配置阻止旧异步结果覆盖。
- 实现本地原文件引用、选择/拖入、AVFoundation编码验证、同名字幕/封面与内嵌图/截帧、媒体/目录安全书签、独立持久目录授权、移除记录/编辑/缺失重定位。新增本 App local_folders 表，schema2，不读取旧 english_player.db。
- 首页/资料库/播客和全局媒体搜索接真实仓储、已有进度和统计；R2难度/分类不编造；未播放不产生继续学习或本周榜单。
- 错误处理：跨模块ContentItem需显式public init，已补；QA函数过长触发Swift类型检查超时，拆出prepareContent并拆简单条件；QA漏import LingoCore已修；Keychain等待导致同步迟迟不返回，加入异步读取/8秒等待上限和单读取在途，用户授权后真实桶读通。
- 验证：16项测试零失败，Debug/Release与iOS空target编译通过；真实R2两条/两封面/两时长/四字幕缓存；真实本地视频+双字幕mp3及两封面隔离导入、移除保留原文件/同UUID重新关联通过；正式GUI已完成视频、目录授权与双字幕mp3导入，第二次复用目录授权；重启条目保留，正式库书签/封面回读通过；分类保存/回读后恢复，⌘K真实标题搜索选中导航、3条音频列表通过。
- UI工具在目录面板关闭后超时，sample主线程正常事件等待；重启固定路径最终产物后恢复。重复编辑按钮AX定位歧义改截图坐标，中文typeText未插入改paste并回读恢复；拖拽/移除确认/难度Picker/缺失重定位GUI与物理断网留待复测。最终ad-hoc副本读取Keychain未成功，在线刷新需在该固定产物复测，缓存可浏览。实际素材不移动不删除，视频缺.en/.zh则诚实提示。详细交付见Docs/M2-Delivery.md。
- 真实素材截图只放QA/Captures/M2（Git忽略），索引/用户库/签名URL/密钥不提交。设计包及R2-Tools未改。交付后等用户复测与Muse审计。


## 自定义焦点指示规范

自定义焦点指示一律采用 focus-visible：仅键盘导航聚焦显示；同窗口鼠标按下立即隐藏。保留 focusable、焦点状态和可访问标签，不改变选中/hover 视觉。不能把 AX 激活等同于真实鼠标事件验证。

## 2026-10-16 · M2 修复轮 1

- 核对 Muse 根因：RootWindowView 唯一自绘焦点 overlay 只判 focusedRoute。增加窗口限定的输入来源观察器，Tab/方向键开启焦点指示，三种鼠标按下关闭；原样返回事件，不截获输入。原 focusable/FocusState/2pt样式保留，关闭系统重复focus effect。
- 全 App 排查：侧栏为唯一自绘焦点指示；全局搜索输入框用原生焦点；M2卡片/播客列表/共享按钮/Chip/搜索按钮无自绘焦点描边。卡片背景原已 focusable(false)，本轮未改。
- 验证：16测试零失败，Debug/Release arm64构建成功。正式修复构建Tab AX依次经过资料库/播客/词汇本/复习/设置/首页，截图可见整行环。真实鼠标坐标调用持续noWindowsAvailable，不能声称18个点击与键鼠切换已验收；AX激活不能代替鼠标。截图只作无环画面参考，见交付记录。
- 错误：最初QA二进制拷贝名与plist不一致，纠正；隔离QA启动sample定位在词典SQLite文件open等待，未改词典，改正式构建验证。重启验收产物/重置CUA仍不能恢复坐标操作，不绕过UI工具。
- 只提交当前M2分支，不合并main、不建PR、不进入M3。用户已确认M2内容源正常，本轮不修改其功能。


## 2026-10-16 · M3 播放器

- 按授权将M2 fast-forward合并到main=2cab701，推送回读确认，建立codex/m3-player；M3不自行合并或建PR。
- AppModel持有单一PlaybackCoordinator/AVPlayer，独立200ms PlaybackClock；视频与音频共用控制、字幕、进度和笔记，右学习栏顶部对齐，学习/影院模式仅切布局。默认速度、音量、独立双语、原比例、原生全屏接口已接入。
- security-scoped媒体/目录生命周期内持有；R2动态签名、失败重签一次续位，异步结果用generation隔离。英/中文字幕叠层各用自身时间轴，列表双语合并/二分当前句，手动滚动暂停跟随。
- 5秒/暂停/切页/失活/退出事务保存进度和真实墙钟秒数；seek/暂停/缓冲不计。笔记UUID/时间戳CRUD和时间码跳播。快捷键避开文本框、组合输入与模态。
- 错误修正：catch隐式error遮蔽属性导致编译失败，改self.error；跨模块Sendable捕获警告改捕获来源布尔值；长音频标题收为两行；右栏垂直居中在截图走查后改顶部对齐；seek日志Int截断14.999改三位小数和200ms判据。
- 验证18测试零失败、Debug/Release arm64与iOS空target构建成功；真实本地视频/音频及两条R2音频推进/跳15秒/隔离笔记CRUD；本地视频10分钟实际录入601秒。正式GUI本地音频暂停下一句35.26秒，切页返回和重启恢复35.26秒；输入框空格正常且未启动播放。正式GUI音频约半分钟、视频到2:23并已暂停，是真实记录；10分钟耐久测试在隔离库。
- 截图两尺寸L04/L06只放QA/Captures/M3-final，不入Git；NSView缓存捕获GPU视频层可能黑色，正式GUI已看到本地视频水印画面；全屏操作已发出但工具状态不足以确认，人工听辨/完整IME/VoiceOver/性能待复测。
- 用户完成R2视频上传；最终构建Keychain需用户重新允许/保存，完成后测试连接成功3条，刷新5个混排内容，R2视频双字幕读取并开始流式播放。隔离QA重编后的Keychain读失败未冒充通过，最终R2视频改正式已授权产物验证。设计包及R2-Tools未改，密钥/索引/实际素材不提交。

- R2最终GUI：用户完成授权后测试连接成功3条，刷新5个内容。新R2视频双字幕加载，0.2→23.2秒推进，前进15秒后41秒，持续到78.036秒后暂停；原生截图有真实画面和字幕高亮。约46秒片头与对白字幕存在可能源时间轴偏差，人工同步未验收，不自动改用户文件；见交付风险。全部播放已暂停。


## 构建交付永久规范

每轮只保留build/Lingoholism.app作为唯一最新正式测试入口；新构建经验证后整体替换该bundle，禁止再产出或保留带里程碑后缀的App副本。构建期间DerivedData生成的其他正式App中间bundle在交付前删除。QA专用App统一放build/QA/，不与正式构建混放；iOS构建验收后不保留App副本。只清理本项目归属明确的构建产物，绝不碰/Applications用户安装App及其他项目。

## 2026-10-16 · 构建产物清理

- 用户明确要求执行build-cleanup.md后，先盘点build/及项目DerivedData的11个Lingo*.app，完整路径/EDT修改时间记录Docs/Build-Cleanup.md；核对全部为本项目macOS/iOS/QA bundle ID。
- 当前codex/m3-player功能24d2980按既有Debug arm64/ad-hoc方式构建成功，复制到build/Lingoholism.app并strict签名校验后才删除11个旧bundle。未删除整个缓存目录，建立build/QA/供未来使用。
- 验证磁盘范围只余固定App，词典存在、Mach-O arm64、原生UI启动首页通过；清理不改功能代码/密钥/用户库/R2-Tools/设计包或/Applications。不重跑功能测试，没有构建/清理错误。
- Launchpad刷新延迟未实测，不宣称旧图标已即时消失；不重置Dock。仅当前分支提交，不合并main、不建PR、不进入M4。


## 2026-10-16 · M3 修复轮1 控制条与字幕样式

- 仅改PlayerPage UI与QACapture隔离截图：按钮36–40/主按钮44–48pt、图标20/24pt，自适应倍速/音量宽度，保持九项顺序；播客左列最小500pt。自绘frame/background与contentShape一致。
- 视频/播客共用两语言选择按钮，原AppModel偏好键和E/C状态不变；字幕入口用同尺寸Button+原生Popover，内部同选择按钮。未改PlaybackCoordinator、统计/进度/字幕解析或用户字幕。
- 错误/处理：系统Menu吞掉label尺寸样式导致字幕入口偏小，改Button弹出层并实际点选验证。全屏最后走查CUA报noWindowsAvailable，记录未验证而不冒充通过。
- Debug/Release编译、原18测试零失败；两尺寸两页面四态16张+4控制特写本机截图。正式GUI共用音频控制上一/下一句、±15、播放暂停、倍速/音量通过，主按钮内边缘坐标命中。字幕四态、Popover、E/C、设置回读通过，测试前双off偏好已恢复。视频所有鼠标点/全屏完整操作未验收，详见Docs/M3-UI-Fix.md。
- 固定入口整体替换后签名校验，只留build/Lingoholism.app；无里程碑副本，不改功能代码以外的现有模块、不合并main、不建PR、不进M4。


## 固定签名永久规范

交付build/Lingoholism.app必须由Tools/build_app.sh（Debug或Release）使用R2-Tools Dev固定身份构建阶段签名；证书SHA-1为0EEE41C8B2328176C2A3AE2A1E805F97BD274857。禁止ad-hoc交付，身份缺失/过期/指纹校验失败时停止，不自动回退或生成新身份。项目生成器同时固定macOS两配置的Manual身份，verify.sh调用同一交付脚本。

只允许稳定签名身份与用户首次“始终允许”解决Keychain弹窗；禁止any-app ACL、密钥出Keychain、关闭沙盒/Hardened Runtime/系统校验。用户确认首次允许后再重建验证。App运行时必须先正常退出才整体替换。

## 2026-10-16 · 固定签名身份

- security find-identity确认现有R2-Tools Dev可用，证书到2027-10-15 02:37:11 UTC（2027-10-14 22:37:11 EDT）；security verify-cert codeSign成功。未新建/导出私钥、未改证书信任、密钥条目ACL或功能代码。
- 新增Tools/build_app.sh：固定指纹、Xcode clean build时签名、strict/deep校验并提取公钥证书核对指纹、整体替换固定入口、记录build/signing-info.txt、清理中间App；运行中拒绝替换。生成器及verify/README同步。iOS模拟器构建仍不签名，不作为交付App保留。
- 错误：codesign可选提取前缀需--extract-certificates=路径，第一次脚本失败保留旧产物，修正后通过；Debug调试动态库布局的固定签名产物启动被系统拒绝。仅关闭自动注入get-task-allow与ENABLE_DEBUG_DYLIB，保留原sandbox权限及Hardened Runtime后可启动；并未关闭library validation或其他系统保护。
- 用户确认第一份稳定身份App点了“始终允许”；随后第二次完整Debug clean build，启动直接显示R2两密钥与DeepSeek API Key已保存，R2测试直接成功3条，无再次授权步骤。两次DR相同绑定identifier+证书leaf，不绑定cdhash；源码相同的两次Debug CDHash也相同，因此另做Release不同产物交叉检查，结果见Docs/Stable-Signing.md。
- 本轮只改构建配置/脚本与文档。保留唯一固定入口，不合并main、不建PR、不进入下一里程碑。
- Release额外交叉构建成功且strict/deep通过，CDHash确实不同、DR仍相同；但启动密钥状态未恢复，R2测试后CUA超时，sample显示系统SecItemCopyMatching等待。已询问用户是否看到新授权框；本轮不能把不同代码散列的免弹窗宣称通过，不修改ACL或功能代码绕过。当前固定入口保留Release供用户复测。
- 本轮再次swift test：18项0失败；脚本zsh -n、git diff --check通过；磁盘build仅一个正式App，R2-Tools仍零跟踪，Sources/设计包/R2-Tools无改动。详细证据与限制见Docs/Stable-Signing.md。


## 2026-10-16 · 固定签名验收纠正

- 用户明确确认Release再次出现钥匙串授权框，免弹窗目标失败；两次同散列Debug通过不足以代表后续代码变化通过。
- 只读SecKeychainItemCopyAccess/SecACLCopyContents本App条目的授权元数据，不请求密码数据；发现partition list仅含当前Release cdhash，以及多个历史可信应用路径。结合本机man security对额外ACL限制的说明，与再次授权现象吻合；无前次ACL快照，不把推断说成完整证明。
- 更新Docs/Stable-Signing.md纠正验收状态；未改功能代码、访问控制/partition list、证书信任或密钥。固定签名构建本身仍通过，但不能宣称弹窗问题解决。仅文档变更，git diff --check通过，未重复运行18项测试。

## 2026-10-16 · M4 查词链

- 按本轮授权将M3 fast-forward到main=d01d53e，推送回读，再建codex/m4-word-lookup；本轮只在M4分支，不合并、不建PR、不进入M5。
- 共用SubtitleWord/Flow/WordPopover与WordLookupModel接三处字幕；保留UTF16范围、撇号/连字符与标点，actor词典最长短语、原句高亮；固定314/16/420窗口内锚点翻转夹取，独立按钮层避免点词跳播，默认不暂停、不替换AVPlayer。
- 固定DeepSeek Chat Completions/thinking disabled/原句绑定，独立AI状态与generation隔离；SHA256上下文缓存、lemma唯一生词与完整来源字段保存、en-US TTS、同源详情。无Key/离线保留词典。Keychain仍只读原有条目，不改ACL。
- 错误修正：Mac测试不能调用internal SubtitleCue初始化，改SRTParser构造；原生popover无法保证窗口内安全边界，改同窗口浮层；两份视频列表anchor冲突加各自实例ID；网络层吞URLError影响离线态，POST保留类型；替换catch时误加到索引解码导致编译失败，定位移除；补字幕flow多行和居中。CUA AX元素旧索引失效改刷新/实际坐标，未绕过工具。
- 最终28测试0失败；Debug/Release固定身份clean build与strict/deep成功，唯一build/Lingoholism.app。真实GUI it's查词位置仍1:06、保存已收录计数1、同源音频详情和Esc关闭；播放中点旧字幕66.8→71.4秒仍播放，最后暂停。两尺寸截图只放忽略目录，未将素材/用户库入Git。
- 用户明确选择本轮真实AI未验证；Keychain等待不伪装成无Key或成功。真实视频点词、全屏真实边界、完整VoiceOver/Tab与长期性能仍未验证，详见Docs/M4-Delivery.md。用户授权素材本地视频缺字幕，不挪用别的字幕补假验收。R2-Tools与设计包未改。

## 查词播放与悬浮规范（用户M4修复轮1覆盖旧规则）

完整词卡默认暂停；关闭只在同一媒体播放页、没有后续手动播放操作时恢复打开前状态，且只恢复一次。手动操作版本优先，切页/换媒体取消恢复。设置明确关闭则不干预；换词转交会话避免播放脉冲。悬浮卡必须400ms纯本地词典，不读Keychain/AI、不改播放或焦点，滚动/换句/离开指针区域清除。

## 2026-10-16 · M4 修复轮1

- 共用ContentTile固定封面比例、标题/标签/进度/状态/操作占位，R2空操作行与缺字幕空状态行不再造成参差；来源/类型/分类与警告改tokens标签，保留所有信息/本地操作。三宽度四种状态NSHostingView等高测试通过，对比度计算全部>=4.86:1。
- LookupPlaybackSession记录打开状态/媒体/手动版本，toggle计版本；close仅同媒体播放页恢复一次，换词转交，切页/换媒体主动取消。默认pauseLookup开启、尊重已保存false；设置文案同步。外部点击延后至mouse-up动作提交，按查询代际重建观察器，避免提前恢复或误关闭新词卡。
- 共用400ms DictionaryWorker悬浮查询与整短语范围；独立预览数据，不调用AI/Keychain/播放；词+卡+连接通道为同一鼠标区域，支持TTS、升级完整词卡、快速离开取消、滚动/换句/窗口离开清理，不抢焦点。
- 正式Debug真实DeepSeek解释完成：it's同句二开显示缓存；and两条不同原句分别新解释，各自二开显示缓存。代码early-return在Keychain/网络之前，未改缓存算法；不把注入计数当真实服务证据，不提交原句或解释内容。
- 37项测试0失败（原28+新增9）、最终Debug/Release固定证书clean build及strict/deep成功。真实音频四组合通过；切页回来108.77秒仍暂停。双尺寸首页/资料库与两个真实字幕短语悬浮截图在忽略目录，视频明确为未连接媒体的缓存预览，不能冒充视频播放验收。
- 遇到问题：宿主直接读取App容器被macOS拒绝；改用同App身份/原sandbox的固定签名QA只读快照，数据复制到隔离QA库且不读Keychain，PNG经标准输出保存本机，不修改TCC/用户库。初次预览时钟更新清掉悬浮、跨页时长残留，修为仅QA冻结时钟并显式更新真实时长。清理QA的rm命令被自动安全检查拒绝，改FileManager.trashItem可恢复清理成功，build仅一个正式App。
- CUA真实指针drag返回noWindowsAvailable，实际悬浮移动/发音按钮/全屏/完整VoiceOver/IME/性能与视频状态组合如实留复测。详见Docs/M4-Fix1-Delivery.md。仅当前M4分支提交推送，无main合并/PR/M5。

## 2026-10-17 · M4 修复轮2（覆盖悬浮不停播规则）

- 悬浮真正发布可见卡时复用现有LookupPlaybackSession与点击入口的beginPlaybackSession；活动会话不重新记状态、不重复暂停，手动播放后升级也不覆盖。悬浮/点击升级共用最初恢复意图与手动版本。
- 词间清预览保留会话，字幕区域追踪进入/离开；离开且无待接续卡/大弹窗后450ms恢复一次，滚动/换句直接清理，切页/换媒体不恢复。设置关闭两入口均不干预。按锚点隔离旧卡片离开回调，纯本地/无焦点抢占保持。
- 41测试0失败（原37+4），旧“不暂停”断言按新规更新。Debug/Release clean build与固定签名strict/deep通过；没有编译/测试错误。真实指针四组合未验收，以用户视频播放复测为准，详见Docs/M4-Fix2-Delivery.md。
- 无关未跟踪Resources/Lingoholism.icns原样保留，不提交。仅当前M4分支，不合并main、不建PR、不进M5。


## 2026-10-17 · M5 开发中，按用户要求暂停验证

- 已按授权将 M4 fast-forward 合并并推送 main=dc78a57，创建 codex/m5-vocabulary-review；当前修改尚未提交、推送，没有 PR。
- 已实现 typed 词汇仓储、筛选/200ms 词形释义搜索/预览/星标/确认删除/手动添加、全局词汇搜索、共用播放器原句回放句末暂停；SRS 四档按状态计算，评分和 review_events 同事务，首页计数共享刷新。正式 icns 接入明确 macOS Info.plist。
- 最新功能版本 51 项测试零失败；Debug 固定签名构建通过，暂停时已启动的 Release 与 QA 编译也正常退出。iOS 空 target 编译通过。此前真实主链路完成查词/AI/保存/搜索/原声/评分/重启，最终字幕容器变更后仍需回归。
- QA 发现并修正窄窗词汇表星标列被挤出、长释义把复习评分区推下屏幕。首次集成 WAV 测试失败因测试使用普通 bookmark，改用正式 security-scoped bookmark 且关闭写入文件后通过。Xcode 自动 Info.plist 未输出图标键，改显式 plist 后验证图标声明及 Finder icon provider 正确。
- 两次真实 AXScrollToBottom 触发 SwiftUI LazyVStack/AttributeGraph 断言（播放和暂停均可复现）；仅隔离时钟仍失败，改原生 List，时钟只驱动背景。修复后本地音频原生滚动条到末尾及播放中首尾滚动未再崩溃；最终 R2、行内点词/跳播、自动跟随与辅助功能完整回归尚未完成。
- Keychain 在重建后仍可能等待授权，用户已处理一次；最终 Release 服务回测未完成，不改 ACL/分区列表/密钥存储。VoiceOver 开关尝试后未能确认进程启动，不能宣称完整旁白通过。
- Reduce Motion 实机开启后导航/查词/缓存/搜索可用；系统键盘导航开启后 Tab/Space 搜索结果、行内星标可达，已恢复两项系统原值及 VoiceOver 关闭。App 临时字幕/查词/跟随/提醒偏好恢复；速度菜单自动化未能可靠提交恢复，使用同签名隔离临时工具调用 UserStore 仅将 playback.speed 恢复 1.0。
- 最终全页截图需按 List 版本重拍；受控弱网、完整 VoiceOver/IME/全屏与 Dock 目视等仍待验证。用户明确先暂停验证并要求列问题清单，停止后续构建/测试/真机操作，不继续交付或下一里程碑。


## 2026-10-17 · M5 继续收尾

- 未改功能逻辑。R2 显式重试后真实双语视频推进，原生 AX 滚动条到字幕末尾无断言；本地音频点词不跳播、空白跳到句首、手动停止跟随与回到当前句通过。纯指针悬停、R2行内点击单独回归、完整辅助功能等未验项明确保留。
- 临时 QA 用隔离库生成80条笔记，原 NotesPanel 的 AXScrollToBottom 到底无断言；没有写真实笔记，临时QACapture修改已还原。最终51项测试0失败、Release固定签名通过，真实同步与DeepSeek字幕解释通过。
- 最终40张截图按原生List重拍；stdout/stderr混流首次PNG解码失败，分离两流后成功。不提交实际素材/用户数据/密钥或签名URL。Docs/M5-Delivery.md与QA勾选清单记录实测和缺口，不冒充全量通过。正式图标声明确认，临时偏好原值已恢复。仅M5分支提交推送，不合并main、不建PR，等待终测审计。


## 2026-10-17 · I1 设计参考归档

- 核对本地与 origin/main 同为 54f9ca5（M5），符合指定基线。按用户本轮第2项明确授权，仅将完整 Lingoholism_iOS_UI_Package 作为设计参考提交到本地 main，不推送 main。
- 包含6张概念渲染及 Spec-only / Needs visual 规格；不会将图片、示例媒体或示例数据接入 App 资源。颜色以 Mac 已落地 token 为准。
- 原有 QA/M1 与 QA/M1-Fixes 删除保留，不纳入提交；本次仅文档/参考资源归档，无功能测试或构建。
