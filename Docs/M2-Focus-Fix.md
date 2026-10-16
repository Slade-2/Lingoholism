# M2 修复轮 1 · 2026-10-16

## 修改

侧边栏焦点描边改为 focusedRoute 与 keyboardFocusVisible 同时满足才显示。窗口内 Tab/方向键开启可见焦点，鼠标 left/right/other down 隐藏；事件不消费，观察器销毁时移除。保留 focusable 与原有选中/hover/全行命中范围、标签。

同类排查：全 App 唯一自绘焦点描边是侧栏。共享按钮、Chip、工具栏搜索、M2卡片和播客行没有自绘焦点描边，无需更改；全局搜索框使用系统焦点。规范已追加 agent.md。

## 自测

- Debug/Release arm64：BUILD SUCCEEDED。
- swift test：16 项，0 failures（含原有全部测试）。
- Tab：AX依次聚焦资料库、播客、词汇本、复习、设置、首页；实际截图看到整行清晰焦点环，并从资料库移到首页。没有删除焦点环或focusable。
- 六行×图标/文字/空白：**未完成真实鼠标验收**。CUA 坐标操作持续报 noWindowsAvailable；重置工具和重启固定产物后仍未恢复。AX激活可切页，但不会产生原生鼠标事件，不能据此证明环隐藏。
- Tab后鼠标清环/移开鼠标不残留：**待用户复测**，同上工具限制；代码按窗口原生mouseDown处理。
- Tab移出侧栏：当前系统Tab遍历在六行间循环；完整外部焦点遍历待复测。
- [1360×840无环画面参考](../QA/Captures/M2-Focus/mouse-selected-1360x840.png)：Retina 2720×1680，正式构建首页画面；工具激活/截图状态不一致，因此不将此图冒充已完成真实鼠标点击证据。截图本机保留，不入Git。

## 交付边界

修复构建：build/Lingoholism-M2-Focus.app。仅当前 codex/m2-content-sources 提交推送，main不变，不建PR。等待用户真实鼠标复测与Muse审计，不进入M3。无视觉规范冲突。
