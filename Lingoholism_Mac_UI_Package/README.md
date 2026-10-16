# Lingoholism · Design Handoff v1.0

面向 macOS 客户端工程的 UI / UX 交付包。设计基于确认的浅色 Lingoholism 概念图，文件中尺寸和时间均为**建议开发基线**，不宣称来自完整 Figma 标注。

## 文件

- `Lingoholism_Design_Handoff_v1.0.pdf` — 可读、可分享的设计交付文档
- `Lingoholism_Design_Handoff_v1.0.md` — 可编辑的主规范源文件
- `design-tokens.json` — 单一设计数值集合
- `lingoholism-tokens.css` — Web / Tauri / Electron Token 映射
- `LingoDesignTokens.swift` — SwiftUI 常量映射
- `sample-data.json` — Cue / Word / Playback 示例数据
- `QA_CHECKLIST.md` — QA 检查列表
- `reference-concept.jpeg` — 用户确认的概念图，仅做参考

## 开发建议

1. 先在真实 `1360×840 pt` macOS window 中实现原生标题栏、Sidebar 和 Toolbar。
2. 做播放器和统一字幕时钟，再做点击词浮层，最后串接词汇与复习。
3. 保证原生键盘、聚焦、字幕点击命中、可访问性和离线回退。
4. 文档中的收藏数、进度、复习数量为示意值，真实版本由数据驱动。

版本 1.0 · 2026-10-15
