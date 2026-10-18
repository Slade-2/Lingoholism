# I1 以模拟器验收通过收尾（2026-10-18）

## 提交与范围

- 基线 main / origin/main：`54f9ca5` — `feat: add vocabulary and spaced repetition review with M5 QA evidence`。
- 设计包归档提交：本地 main `7cfeab9` — `docs: archive iOS design handoff references`，未推送 main。
- 收尾分支 `codex/i1-foundation`。用户已明确授权本轮提交并推送该分支；真机验收推迟，与 I2 合并进行。不创建 PR、不合并或推送 main，不进入 I2 开发。
- 原有 `QA/M1`、`QA/M1-Fixes` 删除不属于本次改动；为保持工作区干净，单独保存在本地 stash `d45b9b0c9a3dccef6c237ca46d3a435b334c565e`，不纳入I1提交。

## 已实现

- 充实现有 SwiftUI iOS App target，与 Mac 并列链接同一 LingoCore；iPhone、iOS 17+、浅色、自动签名，无预置 Team / 证书 / provisioning profile，无付费 capability。
- 五个系统 Tab、各自 NavigationStack、头像 Settings、真实返回。Learn 无历史时为资料库，有历史时选择最近记录；打开详情不生成假播放记录。当前详情明确说明播放器在 I2 接入。
- 共享 ContentCatalog 负责来源隔离 ID、缓存封面、真实进度装饰与排序，Mac 也使用此实现；iOS ContentRepository 使用原有 IndexCache / R2Connection / UserStore，先显示同源缓存再读 Keychain 和联网，失败标记过期，封面/双字幕持久缓存。
- 沙盒复制导入在 LingoCore actor 中执行，支持文件 provider 协调读取、原生编码验证、真实时长、同名封面/内嵌图/视频截帧。UUID 目录 + 相对文件名可适应容器路径变化，存储位于 Application Support/Media。文件选择器允许媒体、SRT 和封面多选；受 iOS 文件授权限制，单文件授权不能枚举同目录时须同时选择配套文件。只匹配同目录、同名 `.en.srt` / `.zh.srt`，普通 `.srt` 不推定语言。
- 导入失败清理沙盒副本；保存媒体/相对路径/时长在同一 SQLite 事务。确认删除后移除记录和 App 内媒体/字幕/封面；原文件不动，数据库删除失败回滚暂移文件。难度/分类编辑仅本地内容可用。
- 用户库 schema 3 → 4 只增 `managed_filename`，不改 Mac 书签与旧记录；UUID/时间戳保留。词典仍是同一份 `ecdict.sqlite`，只读查询。Mac 私有 DictionaryWorker 下沉共享，未复制词典业务。
- iOS 设置独立 Keychain service `com.slade2.lingoholism.ios.v1`。R2 与 DeepSeek 分别保存/清除，保存后清空表单，留空保留已有值；无 Mac 密钥迁移。复用核心配置校验与 DeepSeek models 测试；I2 解释仍使用现有固定 Chat Completions 协议和缓存。
- 查词暂停默认开、默认速度保存至同一用户偏好接口，行为在 I2 接入。Vocabulary / Review 是明确的 I1 空状态，数量从用户库读取。
- iOS 调色板由 Mac 已落地颜色源生成，几何参数由 iOS 包生成；Environment 注入主题可替换整套 palette。颜色构造仅位于主题文件，视图不硬编码色值。R2/视频、来源/分类、音频与字幕警示标签对比度分别 4.86、5.41、13.28、13.10。
- AppIcon 9 张尺寸由 `Resources/Lingoholism.icns` 内图生成，1024px 无 alpha；未接入任何设计概念图或示例媒体/数据。
- Settings、空状态、导入、内容详情属于按规格实现的页面，不宣称有像素级视觉稿。

## 验证状态

- macOS `swift test`：**65 项，0 失败**（原 51 + 新增 14）。包含 iOS 仓储同源离线回退/过期、冷启动缓存先于 Keychain、来源隔离、旧请求隔离、封面缓存、字幕配对规则、复制/删除、导入和删除失败回滚、旧库迁移、真实 Learn 历史。
- Mac Debug / Release：`Tools/build_app.sh` 固定 R2-Tools Dev 身份 clean build 成功，strict/deep 验签通过，正式构建仅 `build/Lingoholism.app` 一份，最终为 Release。
- Mac 正式 GUI：首页/资料库可读 5 条真实混排内容，词汇本可读现有 4 词，复习真实 0 到期/4 次今日评分，正常退出。新签名构建的 R2 自动刷新回退缓存，未确认当前 Keychain 授权/联网成功；不冒充服务回归通过，不改访问控制。
- 测试日志中的 contacts/CoreData 4097 是原有 Mac GUI 测试即有的系统服务日志（基线和本轮均出现），不影响测试断言；未读取通讯录或修改权限。
- iOS 26.5 / 23F77 runtime 已经由正常 simctl 验签安装，历史 iPhone 17e QA 模拟器成功启动（历史技术证据保留，17e不再作为验收依据）；此前 runtime/空间阻塞已解除。安装使用 `--move`，下载目录仅余约44KiB阶段元数据，无重复8GB下载包。
- 完整 iOS Simulator build 成功，AppIcon 与 ECDICT 资源均正常编译打包；默认 Xcode 模拟器签名构建/安装/启动成功。iPhoneOS arm64 完整构建也通过，但使用 `CODE_SIGNING_ALLOWED=NO`，不能作为已签名真机安装包。
- 历史 iPhone 17e / iOS 26.5 自动化运行记录（不再作为验收依据）：**16 项单元测试 + 2 项 UI 测试，0 失败**。包括14项 I1 核心测试、打包只读词典、独立测试 service 的真实 iOS Keychain 读写/重开/清除，以及通过界面输入 ran 查到 run、五 Tab 逐个进入设置再返回。
- 系统 Files 选择器手动导入有效的2秒H264 QA视频及三份字幕：本地列表显示条目、真实截帧封面和来源；SQLite/文件回读确认仅`.en.srt`/`.zh.srt`配对，普通SRT未复制，媒体SHA256与原件相同，没有生成播放历史。Learn无播放记录时显示资料库。点击产品删除确认后，UUID目录和数据库记录消失，4个原始文件仍在。素材仅在`build/QA/`及本轮隔离模拟器 Files 内，不进入产品资源。
- 用户在模拟器设置独立录入R2凭据并确认保存后，生产App重启真实同步成功：3条内容（1视频、2音频），3封面+6字幕共9资源缓存齐全；原生图像解码验证封面为800×800、800×800、1280×720。真实R2数据下复跑五Tab Settings往返测试1项通过；实际Library截图确认音频封面、R2/类型标签正常显示，未编造时长或学习进度。首次索引来源为真实R2，不读取/迁移Mac密钥，不注入假索引。凭据和签名URL未进入QA报告/日志。
- 仓库源词典、Mac正式App、iOS模拟器App、iPhoneOS App的ECDICT SHA256相同：`ff3081ee001b260f75daaf95bf0f6f29de767b83fac19a87b4148b509bfe7a5d`。
- 本轮发现并修复两项验证问题：测试target Debug未与宿主一致设置`ONLY_ACTIVE_ARCH`，导致x86_64链接arm64失败；模拟器关闭签名会缺少Xcode注入的application-identifier，导致Keychain访问失败。测试target配置已对齐，README/verify.sh使用正常模拟器签名；复用既有Keychain测试，原断言完整保留。未新增付费capability、预置Team或修改Mac签名。

## Muse 独立 GUI 点验（用户提供的验收结论）

Muse 独立点验通过，结论与本阶段已有验证一致：五 Tab 导航；资料库3条真实内容与标签；条目详情路由；词汇/复习空状态与真实计数；查词验证 ran→run；设置页凭据状态、查词暂停默认开、默认速度、模型锁定。此结论来自用户本轮提供的 Muse 点验记录，本轮没有重新运行 GUI 或模拟器。

## 真机安装清单（I2 验收时执行，免费个人团队）

1. Xcode → Settings → Accounts 添加你自己的 Apple Account（已有则跳过）；无需购买开发者计划，不向任何人提供密码或证书。
2. 打开仓库根目录 `Lingoholism.xcodeproj`，scheme 选 **LingoholismiOS**。
3. 选 iOS App target → Signing & Capabilities → 保持 **Automatically manage signing**，Team 选你的 **Personal Team**；不要改 Mac target 的固定签名设置。
4. 用线连接并解锁 iPhone 17 Pro，在手机上信任此 Mac；按系统提示启用 Developer Mode。Xcode 顶部 destination 选择该 iPhone，按 Run。若 bundle identifier 提示被占用，只在 iOS target 改成你自己的唯一标识后再 Run。
5. 首次系统要求信任开发者时，在 iPhone 的“设置 → 通用 → VPN 与设备管理”信任你的个人开发签名，再打开 App。
6. App 头像 → 设置，重新录入 R2 / DeepSeek 凭据并保存/测试；不要把密钥发进聊天、仓库或截图。词汇 Tab → 查词验证，输入 `ran` 应得到 `run`。
7. 测 R2 封面与列表；断网强退重开应显示“缓存索引 · 数据可能过期”。Library 用 Files 导入真实本地视频及同名字幕，确认列表后删除并核对 App 内文件消失、原文件保留。这些真机步骤推迟至 I2 验收；不阻塞本次已获授权的 I1 提交收尾。

## 构建与证据位置

- Mac 正式入口：`build/Lingoholism.app`；签名摘要：`build/signing-info.txt`。
- iOS 模拟器 App：`build/iOSSimulator/Build/Products/Debug-iphonesimulator/LingoholismiOS.app`，与 Mac DerivedData 分开。
- iPhoneOS 未签名 QA App：`build/QA/I1/iOSDevice/Build/Products/Debug-iphoneos/LingoholismiOS.app`，真机由用户 Personal Team Run，不把未签名QA包作为可安装交付。
- 最终测试日志：`build/QA/I1/2026-10-18/mac-tests-final.log`、`mac-release-final.log`、`ios-tests-final.log`；结构化结果：`IOS-Tests-Final.xcresult`、`ios-test-summary.json`。手动导入/删除证据：`manual-import-before-delete.json`、`manual-import-after-delete.json`与相应截图。
- 本轮未完成的 iPhoneOS / Simulator 构建归档：`build/QA/I1/iOSDevice-incomplete/`、`build/QA/I1/iOSSimulator-incomplete/`；仅作失败诊断，不能安装。真机应由 Xcode Personal Team 构建安装。
- QA 日志、runtime 临时下载和截图：`build/QA/I1/`，全部 Git 忽略。

## 未验项：推迟至 I2 验收，为 I2 硬门槛

以下各项尚未通过，不能用本阶段模拟器、注入断网测试或类型检查代替：

- **iPhone 17 Pro 真机安装与交互**。
- **真实断网重开**（含缓存索引过期提示及网络恢复验证）。
- **DeepSeek 真实联网测试**。
- **iOS 17 最低版本实机运行**。

后续模拟器与真机一律以用户自用的 **iPhone 17 Pro** 为准，I2 轮执行；本轮不创建、切换或操作模拟器。历史17e QA记录仅留作技术记录，不再作为验收依据。完整 VoiceOver / 大字体 / 弱网 / 大文件和长时间操作仍待后续验证。

播放、后台音频/锁屏控制、系统中断、视频横屏、点词 Sheet 属 I2；四档 SRS 复习 UI 属 I3；R2 sync/ 同步属 I4。本轮不开发这些功能，不修改 /Applications 或 R2-Tools。

## 本轮收尾检查

全量 swift test 本轮再次 **65项通过、0失败**（原51+新增14）。仅核对现有 Mac 正式 App 的唯一性、Release签名记录、实际证书指纹及strict/deep验签；不重新构建，不再做GUI验证，不碰模拟器。Mac正式入口保持 build/Lingoholism.app 一份，证书 SHA-1 为 0EEE41C8B2328176C2A3AE2A1E805F97BD274857（R2-Tools Dev）。测试日志位于 build/QA/I1/2026-10-18/mac-tests-closeout.log，按现有.gitignore忽略，不强加入库。

完整I1源码、工程、资源和测试在当前分支收尾提交；build/产物、QA运行文件、密钥及无关QA删除不纳入提交。推送仅限 origin/codex/i1-foundation，并以 ls-remote 回读核对本地HEAD。
