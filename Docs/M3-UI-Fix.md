# M3 修复轮 1 · 2026-10-16

## 改动与边界

仅PlayerPage UI和隔离截图工具改变；PlaybackCoordinator、时长统计、用户库、进度保存、SRT解析及快捷键处理未改，未碰用户字幕。

- 共用控制条：普通按钮40pt、主播放48pt；窄列分别36pt/44pt，图标20pt/24pt，主按钮brandSolid。宽列倍速96pt/音量100pt，窄列80pt/64pt。保持原九项顺序，进度条独立一行。
- 控制条按可用宽度选择尺寸；播客左列最小500pt，为完整控制预留空间。1100窗口下仍保留右侧字幕，未删任何功能。所有自绘按钮在最终frame/background后设置contentShape。
- 视频面板与播客页均使用同一SubtitlePreferences选择按钮：brandSoft/brandText表示显示，中性底/次级文字表示隐藏，VoiceOver含选中和显示/隐藏状态。
- 字幕入口改为同尺寸Button打开原生Popover，内部复用上述选择按钮；这是用户允许更改菜单内开关呈现后的UI选择，避免系统Menu样式把入口压回小图标。三处仍读写原AppModel状态及偏好键，E/C和设置逻辑不变。

## 验证

- Debug/Release arm64：BUILD SUCCEEDED；现有18项测试全部通过，0 failures，日志[tests.txt](../QA/M3-UI-Fix/tests.txt)。固定App strict签名校验通过。
- 隔离原生QA：两个页面×两尺寸×四状态=16张状态截图；另4张控制特写。真实素材只读，QA通过已有媒体装载/seek在42秒取画面，四态注入隔离model，不改正式偏好、不启动耐久播放。
- 视觉检查：1360×840、1100×700的控制完整，不溢出，不压进度条。英/中按钮选中与叠层对应；双关列表保留。NSView缓存截图视频GPU层可能黑色，不改绘制素材填图。
- 正式GUI共用控件：上一句35.26→32.02、下一句32.02→35.26；后退15秒35.26→20.26、前进返回35.26；播放/暂停状态切换，主按钮内边缘真实坐标点击命中；倍速选1.25x，音量改0.5后回读生效。
- 正式GUI播客四态逐个点按钮通过：仅英只英文、双开两行、仅中只中文、双关无叠层且列表保留。最终Popover入口打开、其英文按钮同步页面/叠层，Esc关闭。E/C同步页面，设置页回读双off，与测试前偏好一致；重启已恢复默认速度1.00和音量1。
- 未把AX激活等同于所有鼠标边缘点击。视频页四态采用同组件隔离截图验证，未逐个完成视频页全部真实鼠标位置测试。全屏控件逻辑未改，但最后真实全屏检查工具返回noWindowsAvailable，**原生全屏的完整操作及所有边缘点仍待用户复测**，不声称通过。

## 截图

本机QA/Captures/M3-UI-Fix，Git忽略，避免真实素材入库。Retina2×。特写由原始截图直接裁切，无图像生成或补绘。

| 页面/尺寸 | 控制特写 | 双开 | 仅英 | 仅中 | 双关 |
|---|---|---|---|---|---|
| 视频 1360x840 | [特写](../QA/Captures/M3-UI-Fix/L-01-video-1360x840-controls.png) | [双开](../QA/Captures/M3-UI-Fix/L-01-video-1360x840-both.png) | [仅英](../QA/Captures/M3-UI-Fix/L-01-video-1360x840-english.png) | [仅中](../QA/Captures/M3-UI-Fix/L-01-video-1360x840-chinese.png) | [双关](../QA/Captures/M3-UI-Fix/L-01-video-1360x840-neither.png) |
| 视频 1100x700 | [特写](../QA/Captures/M3-UI-Fix/L-01-video-1100x700-controls.png) | [双开](../QA/Captures/M3-UI-Fix/L-01-video-1100x700-both.png) | [仅英](../QA/Captures/M3-UI-Fix/L-01-video-1100x700-english.png) | [仅中](../QA/Captures/M3-UI-Fix/L-01-video-1100x700-chinese.png) | [双关](../QA/Captures/M3-UI-Fix/L-01-video-1100x700-neither.png) |
| 播客 1360x840 | [特写](../QA/Captures/M3-UI-Fix/L-02-audio-1360x840-controls.png) | [双开](../QA/Captures/M3-UI-Fix/L-02-audio-1360x840-both.png) | [仅英](../QA/Captures/M3-UI-Fix/L-02-audio-1360x840-english.png) | [仅中](../QA/Captures/M3-UI-Fix/L-02-audio-1360x840-chinese.png) | [双关](../QA/Captures/M3-UI-Fix/L-02-audio-1360x840-neither.png) |
| 播客 1100x700 | [特写](../QA/Captures/M3-UI-Fix/L-02-audio-1100x700-controls.png) | [双开](../QA/Captures/M3-UI-Fix/L-02-audio-1100x700-both.png) | [仅英](../QA/Captures/M3-UI-Fix/L-02-audio-1100x700-english.png) | [仅中](../QA/Captures/M3-UI-Fix/L-02-audio-1100x700-chinese.png) | [双关](../QA/Captures/M3-UI-Fix/L-02-audio-1100x700-neither.png) |

## 交付

仅保留build/Lingoholism.app；Debug/Release的其他正式App中间bundle已删除。仅codex/m3-player提交推送，不合并main、不建PR、不进入M4。原型默认复选框由用户本轮明确的选择按钮要求覆盖；颜色沿用tokens。素材字幕偏移不在本轮范围。
