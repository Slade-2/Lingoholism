# I2 播放与查词闭环

基线：main 7d0f544（I1 已获授权快进并推送）；开发分支 codex/i2-player。

- [x] 读取 agent.md、Mac 实现、iOS Handoff/状态矩阵/token；核对 iPhone 17 Pro 模拟器可用。
- [x] 播放协调/计时/笔记下沉 LingoCore，Mac 使用同一实现。
- [x] 核心 R2 渐进媒体缓存、完整命中、断点续存、LRU/容量/清除及测试。
- [x] iOS 播放页面/独立字幕/逐句跟随/横屏、查词 Sheet/AI/幂等保存、笔记。
- [x] iOS 音频 session、Now Playing、远程命令与系统中断。
- [x] 全量 Mac 测试、固定签名 Debug/Release、17 Pro 自动化测试与真实 iOS 两平台构建。
- [x] Delivery 记录证据与完整 Muse/真机清单；追加 agent.md。

本轮不提交、不推送 I2、不建 PR、不合并。GUI 由 Muse、真机上手由用户验收；环境问题最多两次尝试，不下载 runtime，不轮询等待。

## 完成状态

- 自动化：Mac 88/88（原65全部保留，本轮新增23）；iPhone17Pro/iOS26.5 hosted XCTest 48/48。GUI测试未运行。
- 构建：Mac Debug/Release固定签名、strict/deep/指纹通过；实际iOS Simulator App与未签名iPhoneOS arm64通过。Mac固定入口最终Release，仅一份。
- 完整真机/Muse清单、缓存专项记录表与限制见 I2-Delivery.md。自动化与构建已完成，真实服务/物理设备/GUI验收保持待办，构成本分支收尾前置条件。
- 环境曾一次Busy启动失败；唯一一次关闭并行测试重试成功。没有runtime下载、模拟器重置或GUI试探；最终交付同一源码再次48项通过。
- 基线提交仍7d0f544，本轮未提交、未推送I2、未建PR、未合并。

## I2 修复轮1：真实流播 pump 栈溢出

- [x] 先新增小分片/部分Range/空边界夹具，在旧实现记录红灯。
- [x] 请求显式游标/常数栈深、有界推进与EOF/取消/200重建退出；缓存热路径长度/句柄复用。
- [x] Mac 88+新增、17 Pro iOS全量、Mac Release固定签名与17 Pro覆盖安装（保留数据/凭据）。
- [x] Delivery追加红→绿、最终计数及未验范围；不提交/推送/合并/PR，不GUI点验。

修复轮1完成：Mac95/95、iPhone17Pro55/55（均新增7）。旧实现使用最终同一夹具8秒超时/exit1，修复后实际跳播推进成功。Mac Release固定签名与唯一正式App通过；17Pro普通App clean build、验签、覆盖安装成功，无XCTest插件。安装后容器UUID变更，但SQLite存在、各表数量及非空R2配置仍在；未卸载/清数据/读清Keychain，凭据实效待Muse。真实S01E01 GUI播放未验，继续停在原分支，不提交/推送/合并/PR。证据与完整说明见I2-Delivery.md修复轮1追加节及build/QA/I2/Fix1/。

## I2 修复轮2：进度、清缓存偏好、速率显示

- [x] 检查接线；音频scrub发布状态先红后绿；清除偏好路径与速率状态回归。
- [x] 只修三项；Mac99/99、iOS62/62全量、Mac Release固定签名、17Pro普通App覆盖安装并核对已有数据。
- [x] Delivery追加逐项根因/红绿/最终计数、agent.md追加；不提交/推送/合并/PR，不GUI点验。

自动化与构建交付完成。第2项已修正可红→绿证明的偏好落盘依赖视图生命周期问题；清除函数本身未复现修改英文值，Muse原始GUI触发链仍未确定，不宣称已完整复现/验收。新增仅非敏感播放偏好的诊断日志，待Muse按Delivery复验；若再现据日志继续留本分支修复。

## I2 修复轮3

- [x] 检查首页、字幕布局、共享句间跳转与偏好接线，实施F3-1至F3-7。
- [x] Mac101/iOS65全量绿、固定签名Release、iOS clean build与同机保数据覆盖。
- [x] Delivery/agent记录逐项改动、用户真机验收背景与未验证项；不提交/推送/合并/GUI。

## 修复轮3 GUI复验（Codex，用户变更分工）

- [x] 实际基线核对并报告差异：视频66.6%而非约76%，1词、273569541字节缓存，未手工改数据。
- [x] iOS XCUITest驱动与simctl截图/录屏；V1滚动、V2齿轮与标题、V4五相邻词实际取证。
- [x] V4真实失败a→real，改整句统一按可见词边界命中；iOS66/66受影响测试通过，五词复测逐一正确。
- [x] 完成V3/V5/V6/V7可驱动范围；V5保留Mac GUI、无字幕媒体GUI未验，Mac驱动两路失败已停止。
- [x] 普通App clean build覆盖安装、九表摘要一致、完整Delivery/agent记录；Mac101/iOS66，停止不提交。

## I2 修复轮4

- [x] 紧凑行距、固定视频/当前句区域，统一视频控件3秒计时与交互/查词保护。
- [x] Mac101/iOS69全绿、Mac Release固定签名、同机GUI录屏/短词复验、普通App clean build覆盖安装九表一致。
- [x] Delivery/agent追加真实证据与1px逐帧检测限制、真机等未验项；不提交/推送/合并。

修复轮4已完成代码/自动化/构建和可驱动GUI复验，证据build/QA/I2/Fix4/。字幕带默认英文3行+中文2行共114pt，极长句内部滚动。8次实际AX采样视频402×226pt不变；564帧边缘检测有1px差异、严格全等false，未宣称逐像素恒定或全帧无闪烁。原句5短词+programmes命中、视频控件计时/菜单/拖动/查词保护、音频scrub/速率实际通过；真机由用户终验。仍HEAD7d0f544，无提交/推送/合并/PR。
