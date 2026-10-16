# M1 用户复测修复交付

仅 codex/m1-foundation：命中区域、一体化头部、开发菜单显式开启条件。没有进入 M2，也没有改其他页面布局或服务逻辑。

## 改动与同类排查

| 控件 | 原问题 | 本轮处理 |
|---|---|---|
| Sidebar 六行 plain Button | label 撑满但透明区域无 contentShape | 最终满宽×40pt label 添加 Rectangle 命中区域；hover/选中背景覆盖同一行；显式 focusable、FocusState 与整行 2pt 焦点描边；保留 Button、VoiceOver label 和 selected trait |
| ChipBar plain Button（各页面共用） | 胶囊内边距没有显式命中形状，同类风险 | 最终 label 添加 Capsule contentShape，背景与命中轮廓一致 |
| 工具栏搜索 plain Button | Spacer、内边距缺显式命中区域，同类风险 | 最终搜索块 label 添加 Rectangle contentShape |
| LingoButtonStyle | 全 App 自定义主/次按钮样式未声明内边距命中，同类风险 | 在 style 内统一给最终按钮添加与背景相同圆角的 contentShape；首页 CTA、空态动作、资料库配置入口、播放器布局按钮、词典检查、复习入口及全部设置动作均受覆盖 |
| 隐藏的 ⌘K 按钮 | 无可见背景，不是鼠标入口 | 无需扩大，保持键盘入口 |
| 原生 Menu / 标准关闭等 Button | 原生系统标签/样式 | 无自定义命中修复；QA Menu 改为 Debug 且启动参数 --show-m1-views 才出现，Release 编译排除 |

窗口使用 hiddenTitleBar，系统标题仅 Lingoholism 且 titleVisibility hidden；根视图进入顶部安全区。侧栏顶部预留 64pt 后显示 Logo，原生红绿灯保留在顶端头部带，未自绘/覆盖。内容区工具栏仍 64pt。工具栏底层 NSView 通过原生 performDrag(with:) 处理空白拖动，控件保持自身点击行为。

## 自测结果

原生隔离 QA 窗口复用同一 RootWindowView，使用 fullSizeContentView、隐藏标题、透明原生标题栏，空用户库且不读 Keychain。坐标测试使用 1360×840 的 Retina 2× 窗口；每次先切换到另一个入口，再点击目标区域，并用 AX 选中态检查实际导航。

| 行 | 图标 | 文字 | 最右空白 | 上内边距 | 下内边距 |
|---|---|---|---|---|---|
| 首页 | 通过 | 通过 | 通过 | 通过 | 通过 |
| 资料库 | 通过 | 通过 | 通过 | 通过 | 通过 |
| 播客 | 通过 | 通过 | 通过 | 通过 | 通过 |
| 词汇本 | 通过 | 通过 | 通过 | 通过 | 通过 |
| 复习 | 通过 | 通过 | 通过 | 通过 | 通过 |
| 设置 | 通过 | 通过 | 通过 | 通过 | 通过 |

- 搜索块右侧空白点击：打开搜索 sheet，输入框自动聚焦，Esc 关闭。
- Chip 视频胶囊右侧留白点击：AX 选中从全部切为视频。
- 首页 CTA 左下内边距点击：从首页进入资料库。
- hover 和选择使用同一行背景；AX 仍将各导航识别为带中文标签的 Button 和选择态。
- Toolbar 空白执行拖动，未误触搜索或导航；本轮未量化窗口位置变化。
- 键盘：加入显式 focusable 与整行 focus overlay；系统当前 Tab 操作未取得焦点，**完整键盘遍历/焦点环视觉及 VoiceOver 朗读尚待用户复测**，不声称全部通过。
- Debug 构建成功，Release arm64 构建成功，原有 12 项测试全部通过（0 failures）。测试日志见 [tests.txt](../QA/M1-Fixes/tests.txt)。

## 标题栏截图与状态

- [首页 1360×840](../QA/M1-Fixes/L-01-home-1360x840.png)：整窗含原生控件，单层头部，无标题文字/额外分隔空白；侧栏顶到窗口顶部，Logo 与原生按钮不重叠。
- [首页 1100×700](../QA/M1-Fixes/L-01-home-1100x700.png)：同样仅一层头部，搜索和侧栏无重叠。图片为 Retina 2×，分别 2720×1680 / 2200×1400。
- 截图工具捕获原生 frame view，按钮呈系统非活跃灰色外观，保留真实原生按钮位置；未涂色或自绘红绿灯。
- 全屏：通过原生绿色按钮进入，屏幕截图走查确认头部仍单层，侧栏与内容无重叠；系统自动隐藏标题栏控制，Esc 成功退出恢复原生按钮。无新增常驻空白带。
- QA 菜单默认 Debug 窗口不显示；Release 由 #if DEBUG 编译排除。显式参数 --show-m1-views 供开发使用。

## 未验证与残余风险

正式 App 本轮启动卡在系统 SecItemCopyMatching 读取已保存 Keychain 项（sample 栈确认），导致 UI 自动化两次超时。为遵守范围没有改动密钥逻辑，也没有删除/覆盖用户密钥。上述 GUI 检查与截图来自复用同一页面的隔离原生 QA 窗口；**正式沙盒 App 在用户现有 Keychain 环境下的视觉与交互复测仍需完成**。

原生最小化/缩放沿用系统按钮与行为，没有自定义替代；本轮实际验证了全屏进入/退出，未完成最小化恢复及系统缩放全过程。另需复测键盘与 VoiceOver、正式窗口拖动位移。交付后停下，等待用户复测和 Muse 审计。
