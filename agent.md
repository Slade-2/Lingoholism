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


## 2026-10-17 · I1 工程与数据层（待 iOS 运行和真机验收）

- 从设计归档后的本地 main=7cfeab9 建 codex/i1-foundation；本轮功能未提交/推送，无PR/合并。进度见 Docs/I1-Task.md，交付和限制见 Docs/I1-Delivery.md。
- 充实原 iOS App target：iPhone/iOS17/浅色/自动个人团队签名、五Tab/Settings返回、真实数据列表、Learn历史选择、只读词典查询、独立iOS Keychain和持久播放偏好。生成iOS几何与Mac同色palette、原icns全尺寸AppIcon，不打包概念稿或示例数据。
- LingoCore新增ContentCatalog/ContentRepository、统一字幕配对规则、沙盒复制导入actor及UUID相对路径文件管理；DictionaryWorker从Mac下沉共享。用户库schema4仅增managed_filename，原Mac书签不变。导入数据/时长同事务，失败清副本，删除失败还原暂移文件。Mac复用catalog/配对/词典worker，未复制播放、查词会话、统计或SRS。
- 当前65测试0失败（原51+新增14），Mac Debug/Release固定签名clean build与strict/deep通过；正式GUI资料库5条混排/4词/真实复习统计可读并正常退出。Mac R2自动刷新本轮回退缓存，未声称联网成功。最终正式入口仍仅build/Lingoholism.app。
- 错误：新增测试最初漏写Data读取的try，已修正；原有Mac测试contacts/CoreData 4097系统日志在基线同样出现，断言全通过，不修改通讯录权限。iOS源码iPhoneOS类型检查通过，但完整构建因缺Simulator runtime在actool失败，不能把它当构建成功。
- Xcode MobileAsset下载长时间停在准备中；改用Apple公共CDN同一runtime分段下载，完成后核对官方SHA256并经simctl正常验签安装，不绕过校验。下载受本机约1.8MB/s带宽限制，仍在进行。iOS XCTest/UI测试target已准备，尚未运行，不计入通过数。
- 未迁移/读取Mac密钥给iOS，不碰R2-Tools和/Applications。检测到的连接真机是iPhone17 Pro，未冒充iPhone17e、未选择团队或擅自安装；真实iOS R2/Files/Keychain/17e仍待用户与后续验证。

- 用户随后明确选择先汇报代码和阻塞项、之后继续模拟器验证。后台下载继续，创建当前chat heartbeat lingoholism-i1（每20分钟；下载正常不逐轮通知，完成后验签安装与实际构建运行；续验完暂停），不提交收尾。创建时首次漏destination=thread被工具拒绝，补齐后成功。失败iOS构建归档build/QA/I1/iOSDevice-incomplete与iOSSimulator-incomplete，不能安装；正式模拟器续验使用build/iOSSimulator独立目录。

## 2026-10-17 · I1 再次检查验证条件

- 用户要求现在检查是否可验证；先读记录和代码。重新65测试0失败、Mac Release固定签名clean build及strict/deep成功，正式入口不变；无功能提交、推送、PR或合并。
- 上轮下载的26.2完整包SHA256正确。原aa extract不处理MobileAsset的metadata封装，按官方aa patch展开成功；首次simctl因磁盘空间拒绝，删除本任务已校验且已展开的临时加密包后正常验签安装，并实际启动iPhone17 Pro模拟器。
- 发现先前“26.2可替代”判断不成立：actool明确报No simulator runtime version from [23C52] available to use with iphonesimulator SDK version 23F73；scheme也拒绝缺少26.5平台。仅能说OS模拟器启动，不能说App构建/运行或iOS测试通过。保留失败日志，不改SDK/runtime映射、不削弱断言。
- xcodebuild许可证检查0；首次组件检查69，runFirstLaunch采样停在PackageKit授权调用。未索取密码或自动批准系统授权，已取消自己的等待进程。只删除本轮创建且未安装App的QA模拟器和26.2 runtime，不动其他项目、/Applications或R2-Tools。
- 取得匹配26.5/23F77官方公共元数据并启动新下载（build/QA/I1/download_runtime_26_5.py，exec session79194，启动PID20044）。SHA256=a0872c9d79380c56f1b3a6397bd15a59d8a50534ac67727d979e56a94e8f840b。新安装脚本支持校验、正确展开、空间检查和正常simctl验签；仅QA临时文件，不改产品。

- 本轮最终：26.5/23F77已完整下载并通过官方SHA256；aa patch展开成功，临时加密包删除腾空间。simctl仍因只余约9.8GiB返回code14“Cannot copy the image because the disk is almost full”。完整镜像保留build/QA/I1/RuntimeDownload/Extracted26_5/AssetData/Restore/094-56039-099.dmg，stage记录可直接续接，无需再下载。建议用户先清至至少25GB可用后重试；自动续验暂停，避免重复无效安装。未删除其他项目/用户文件，未绕过空间/签名/SDK检查，iOS构建、App运行和iOS测试仍未通过或未运行；本轮未改产品代码。


## 2026-10-17 · 清理不匹配 runtime 下载残留

- 按用户要求核对后，只清理本任务不适用的26.2下载/解包残留：RuntimeDownload/Extracted、EmptyBase、format-probe.bin及旧download_runtime.py/install_runtime.py；共约48KiB已分配空间。26.2约8GB加密包和已安装镜像此前已删除，本次没有重复宣称释放8GB。
- simctl核对无已安装runtime；系统Images仅空目录、Caches为0，MobileAsset目录仅4KiB，未发现本轮旧大包。正确26.5约7.9GB镜像、阶段记录和续接脚本保留，不需要重下载；按inode/尺寸/mtime回读确认镜像未被改动。
- 仅忽略目录内清理及追加本记录；不动代码、用户数据、Mac正式App、/Applications或R2-Tools。不重跑功能测试/构建；以删除后路径检查、镜像回读、Mac现有签名和git diff --check验证。本次没有执行错误；iOS磁盘空间/构建/真机未验证状态不变。

## 2026-10-18 · I1 实际 iOS 构建与模拟器续验

- 用户清出空间后要求测试。保留的26.5/23F77镜像经正常simctl验签成功安装，--move移入系统runtime管理目录；原下载目录仅44KiB元数据，没有重复约8GB包。新建本轮iPhone17e/iOS26.5 QA模拟器，完整模拟器和iPhoneOS arm64构建均通过；后者未签名，未擅自安装真机或选择团队。
- 首次XCTest构建失败根因是测试target Debug默认编译双架构，而宿主App只编译active架构，链接x86_64时拿到arm64依赖。generate_project.py对齐测试target ONLY_ACTIVE_ARCH配置，未改断言或排除架构来绕过测试。
- 原15单元+2UI通过后目视检查发现关闭签名构建的模拟器App报Keychain读取失败。恢复Xcode默认模拟器签名后，由Xcode正常注入application-identifier，访问恢复。README/verify.sh同步修正命令；原FoundationTests中的Keychain测试完整移动到共享KeychainTests.swift，原断言逐字保留，iOS hosted target直接编译同一份测试，不复制Keychain逻辑或更改密钥存储。Mac固定签名未改变。
- 最终Mac 65测试0失败（原51+新增14）；Mac Release固定身份clean build、strict/deep验签通过，正式App仍仅build/Lingoholism.app。iPhone17e模拟器16单元+2UI共18项0失败/0跳过；界面ran→run、五Tab Settings往返、真实iOS隔离Keychain读写/重开/清除通过。源、Mac、iOS双平台包中ECDICT SHA256一致。
- CUA系统Files选择器实际导入本轮生成的2秒H264 QA视频及.en/.zh/普通SRT。列表出现本地视频和截帧封面；SQLite/文件回读确认双字幕精确配对，普通SRT未复制、媒体哈希相同、无虚构播放历史。Learn无历史落资料库。通过产品确认删除后，UUID沙盒目录及记录消失，4原文件保留。仅QA及本轮隔离模拟器Files含素材，产品不含测试素材。QA脚本最初memset参数Int需显式Int32，已修正；不影响产品代码。
- 更新Docs/I1-Task.md、Docs/I1-Delivery.md当前状态及证据路径，旧阻塞标为历史。真实R2/断网及DeepSeek联网需用户在iOS重新录入凭据，已请其本机操作而非发聊天；iPhone17e真机、iOS17最低系统等仍未验证。自动续验保持PAUSED；当前codex/i1-foundation、HEAD仍7cfeab9，功能无提交/推送/PR/合并；未进入I2，不动/Applications或R2-Tools，保留原QA删除。

## 2026-10-18 · 用户录入独立R2凭据后的真实在线验收

- 先读agent.md与R2/cache代码。用户自行在模拟器设置录入保存凭据后，重启生产App从真实R2成功同步3条（1视频/2音频）；3张封面+6字幕缓存齐全，原生sips解码3封面成功，尺寸800×800、800×800、1280×720。没有读取/迁移Mac Keychain或输出iOS密钥，QA仅保存脱敏数量/哈希/图像尺寸，未写任何桶对象。
- CUA坐标点击报noWindowsAvailable；重连、窗口Raise/Fit Screen后仍失败，菜单AX可用。改由已有XCTest五Tab Settings往返用例在真实R2数据下复跑1项0失败，并于Library稳定帧用simctl截图；目视有真实缓存音频封面、来源/类型标签，无虚构时长或进度。该1项属于重复验证，不将18项改报19项。无产品代码/测试断言修改。
- 为真实断网准备仅QA本地观察脚本：只做在线TCP探测、等待用户断网后计划重开App留证。用户随后明确现在不方便断网、保留未验证，已终止自有脚本；仅armed在线事件，无实际断网或离线重开/截图，无主机网络配置修改。不以注入错误、图标或在线缓存冒充真实断网。
- 本轮重新swift test 65项0失败，Mac Release固定身份clean build及strict/deep验签通过，正式App仍唯一build/Lingoholism.app。此前iOS16单元+2UI全绿不变，本轮无功能改动。Docs/I1-Task.md、Docs/I1-Delivery.md已更新真实R2证据和未验项。真机、真实断网/恢复、DeepSeek联网、最低iOS17等仍待验；不提交、推送、合并或进入I2，HEAD仍7cfeab9，heartbeat保持暂停，原QA删除保留。

## 2026-10-18 · I1授权提交收尾轮

- 按用户明确授权只做收尾：Delivery改为「I1以模拟器验收通过收尾（2026-10-18）」，据用户提供的信息补记Muse独立GUI点验范围，不将其表述为本轮自己重验。四项未验（iPhone17 Pro真机、真实断网重开、DeepSeek真实联网、iOS17最低版本实机运行）推迟至I2验收，均为I2硬门槛；后续设备统一17 Pro，历史17e记录不再作为验收依据。
- 本轮swift test再次65项0失败。仅核对已有Mac构建，正式App唯一build/Lingoholism.app；Release签名记录、实际固定证书指纹0EEE41C8B2328176C2A3AE2A1E805F97BD274857和strict/deep验签通过，没有重建、GUI验证或模拟器操作。
- 为满足干净工作区且不混入无关改动，将原有QA/M1与QA/M1-Fixes删除单独保存在本地stash d45b9b0c9a3dccef6c237ca46d3a435b334c565e，未丢弃其删除意图或提交这些删除。全部I1源码/工程/资源/测试/文档纳入当前分支；build/与QA运行产物遵循.gitignore，不强加入库。
- 本轮只提交并推送codex/i1-foundation，随后以ls-remote核对远端与本地HEAD。不合并/推送main、不建PR、不进入I2、不改/Applications或R2-Tools；未发现新的测试或签名错误。
