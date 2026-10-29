#!/usr/bin/env python3
"""Static acceptance checks for the iOS player layout test round."""

from pathlib import Path
import re
import sys


ROOT = Path(__file__).resolve().parents[1]
IOS = (ROOT / "Sources/LingoholismiOS/PlayerView.swift").read_text()
MAC = (ROOT / "Sources/LingoholismMac/PlayerPage.swift").read_text()
MAC_PRESENTATION = (ROOT / "Sources/LingoholismMac/PlayerPresentation.swift").read_text()
IOS_APP = (ROOT / "Sources/LingoholismiOS/LingoholismiOSApp.swift").read_text()
MAC_ROOT = (ROOT / "Sources/LingoholismMac/RootWindowView.swift").read_text()
PLAYER_FILES = [
    ROOT / path
    for path in (
        "Sources/LingoCore/UserStore.swift",
        "Sources/LingoholismMac/PlayerPage.swift",
        "Sources/LingoholismMac/PlayerPresentation.swift",
        "Sources/LingoholismiOS/IOSAppModel.swift",
        "Sources/LingoholismiOS/PlayerView.swift",
        "Sources/LingoholismiOS/RootView.swift",
        "Sources/LingoholismiOS/SettingsView.swift",
    )
]


def require(condition: bool, message: str) -> None:
    if not condition:
        print(f"FAIL {message}")
        sys.exit(1)
    print(f"PASS {message}")


root_start = IOS.index("struct IOSPlayerPage")
root_end = IOS.index("struct IOSPlayerFunctionBar")
page_root = IOS[root_start:root_end]
ordered = [
    page_root.index("IOSVideoPanel("),
    page_root.index("IOSAudioPanel("),
    page_root.index("IOSPlayerFunctionBar("),
    page_root.index("IOSTranscript("),
    page_root.index("IOSPlaybackControls("),
]
require(ordered == sorted(ordered), "portrait page orders 16:9 video/audio panel, function bar, transcript, footer")
require("geometry.size.width*9/16" in page_root, "portrait media panel uses 16:9 width-derived height")
require(
    "114" not in page_root and not re.search(r"(?:IOS|Player)Current(?:Sentence|Cue)Band", IOS),
    "obsolete independent current-sentence band (including 114pt sizing) is removed",
)

caption_start = IOS.index("struct IOSCurrentSubtitle")
caption_end = IOS.index("private struct IOSCueBadge", caption_start)
caption = IOS[caption_start:caption_end]
require("IOSCueBadge(number:index+1,media:true)" in caption, "player caption uses the same ordinal badge component as transcript rows")
require(
    caption.index("IOSSubtitleWords(cue:cue,style:.media,blankTap:blankTap)")
    < caption.index("Text(cue.chinese)"),
    "player caption orders English above Chinese",
)
require('if !clock.playing' in IOS and 'accessibilityLabel("播放视频")' in IOS, "paused video presents a central play control")

row_start = IOS.index("struct IOSTranscriptRow")
row_end = IOS.index("private struct IOSTranscriptBackground", row_start)
row = IOS[row_start:row_end]
require('Text("- "+playerTime(Double(cue.startMs)/1000))' in row, "transcript row shows ordinal and start time metadata")
require("IOSSubtitleWords(cue:cue,style:" in row and "Text(cue.chinese)" in row, "transcript row keeps English primary and Chinese secondary")
require("coordinator.seek(Double(cue.startMs)/1000)" in row, "transcript row tap seeks to its cue")
require("IOSWordHitTarget.closest" in IOS and "lookup?.select(cue:cue" in IOS, "shared subtitle word target routes to dictionary lookup")
require(
    "previous+1<cues.count" in IOS and "ms<cues[previous+1].startMs" in IOS,
    "transcript frame retains the completed cue through the inter-cue gap",
)
require("IOSPlayerSubtitleFrame(position:clock.position,cues:coordinator.cues)" in caption and "chineseCues" not in caption, "captions render one paired frame and keep non-retained gap timing")
require('Text("逐句字幕")' not in IOS, "transcript title row is removed")
require("theme.playerCurrentText" in row, "current transcript text uses its exact semantic color token")
require("modifier(IOSCaptionBackdrop())" in caption, "caption backing hugs the inner text block")
header=IOS[IOS.index("struct IOSPlayerHeader"):IOS.index("private struct IOSAudioPanel")]
require("theme.surface" not in header and "modifier(IOSMediaChrome())" in header, "media header has transparent chrome")

function_start = IOS.index("struct IOSPlayerFunctionBar")
function_end = IOS.index("struct IOSPlaybackControls", function_start)
function_bar = IOS[function_start:function_end]
require('Toggle("逐句自动跟随"' in function_bar, "function bar button: 逐句自动跟随")
require('Toggle("查词时暂停"' in function_bar, "function bar button: 查词时暂停")
require('Button("重试"' in function_bar, "function bar conditional button: 重试播放")
require('Label("播放偏好"' in function_bar, "function bar menu: 播放偏好")
require('accessibilityLabel("逐句跟随")' in function_bar and 'coordinator.subtitleStatus' not in function_bar, "session follow button replaces subtitle status announcement")
print("iOS function bar: 播放偏好 menu [逐句自动跟随, 查词时暂停], error-only 重试播放")

control_start = IOS.index("struct IOSPlaybackControls")
control_end = IOS.index("/// Observe the published display value", control_start)
controls = IOS[control_start:control_end]
for label in ("上一句", "下一句", "字幕循环", "退出全屏", "播放进度"):
    require(label in controls, f"iOS footer control: {label}")
require("IOSPlaybackRateControl" in controls and "playerTime(state.position)" in controls and "playerTime(clock.duration)" in controls, "iOS footer includes rate and endpoint times around a draggable seek slider")
require(controls.index("if fullscreenExit != nil { miniProgress }") < controls.index("HStack(spacing:0)"), "fullscreen places its thin progress row before the single control row")
require("if fullscreenExit == nil { miniProgress }" in controls, "portrait footer includes its thin progress row")
print("iOS footer controls: 播放速度(0.5x/0.75x/1x/1.25x/1.5x), 上一句, 播放/暂停, 下一句, 字幕循环, 播放进度 seek; 全屏增加退出全屏")

mac_control_start = MAC.index("struct PlaybackControls")
mac_control_end = MAC.index("struct SubtitleOverlay", mac_control_start)
mac_controls = MAC[mac_control_start:mac_control_end]
for label in ("上一句", "下一句", "全屏", "播放进度", "SubtitleModeButton"):
    require(label in mac_controls, f"Mac footer control: {label}")
require('control(clock.playing ? "暂停" : "播放"' in mac_controls and "播放速度" in mac_controls, "Mac footer exposes play/pause and playback rate")
require("Self.time(clock.position)" in mac_controls and "Self.time(clock.duration)" in mac_controls, "Mac progress row shows endpoint times around seek slider")
print("Mac footer controls: 播放/暂停, 上一句, 下一句, 播放速度, 字幕循环, 全屏, 播放进度 seek with endpoint times")

require('Button(action:back)' in IOS and '.accessibilityLabel("返回")' in IOS, "video/audio header has a return button")
require('Label("播放菜单"' in IOS and 'Button("设置"' in IOS, "video/audio header menu contains the existing settings action")
require('panelButton("arrow.up.left.and.arrow.down.right",label:"视频横屏全屏"' in IOS, "video panel exposes its fullscreen button")
require('panelButton("list.bullet",label:"打开逐句列表")' in IOS and 'panelButton("xmark",label:"关闭逐句列表")' in IOS, "fullscreen exposes open/close transcript drawer buttons")
print("iOS header/panel buttons: 返回, 播放菜单 [设置], 视频横屏全屏; fullscreen list drawer: 打开逐句列表, 关闭逐句列表")

require("IOSCurrentSubtitle(coordinator:coordinator)" in IOS[IOS.index("private struct IOSAudioPanel"):IOS.index("struct IOSVideoPanel")], "audio page reuses the current-subtitle overlay")
require(
    page_root.index("IOSAudioPanel(") < page_root.index("IOSPlayerFunctionBar(") < page_root.index("IOSTranscript(") < page_root.index("IOSPlaybackControls("),
    "audio and video share the same function bar, transcript and footer",
)
require("IOSOrientation.landscape(true)" in IOS and "IOSOrientation.landscape(false)" in IOS, "fullscreen enters and leaves landscape presentation")
require("IOSPlaybackControls(coordinator:coordinator,chrome:chrome,fullscreenExit:exit)" in IOS, "fullscreen retains the same playback coordinator and footer controls")
require("IOSTranscript(coordinator:coordinator,followState:transcriptState)" in IOS, "fullscreen transcript drawer reuses the same list and follow state")
require("Task.sleep(for:.seconds(3))" in IOS and "func interact()" in IOS, "fullscreen controls have a three-second auto-hide deadline reset by interaction")
require(".preferredColorScheme(.light)" in IOS_APP, "iOS app pins the light color scheme")
require(".preferredColorScheme(.light)" in MAC_ROOT, "Mac app pins the light color scheme")
require("LingoColors.surfaceSubtle" in MAC_PRESENTATION and "LingoColors.brandSoft" in MAC_PRESENTATION, "Mac transcript fill uses existing design-token colors")

banned = re.compile(r"\b(?:Assess|AB\s*Loop|Skip\s*Gap|Mask|Chapters?|Repeat)\b", re.IGNORECASE)
hits = [(path.relative_to(ROOT), line_no, line.strip()) for path in PLAYER_FILES for line_no, line in enumerate(path.read_text().splitlines(), 1) if banned.search(line)]
require(not hits, "player-related source has no competitor feature labels or controls")

literal_color = re.compile(
    r"#[0-9A-Fa-f]{3,8}\b"
    r"|\b(?:Color|UIColor|NSColor)\s*\(\s*(?:red\s*:|#[0-9A-Fa-f])"
    r"|\b(?:Color|UIColor|NSColor)\.(?:red|blue|green|yellow|orange|purple|pink|white|black|gray|brown)\b"
    r"|\.(?:foregroundStyle|foregroundColor|background|tint)\(\s*\.(?:red|blue|green|yellow|orange|purple|pink|white|black|gray|brown)\b"
)
colors = [(path.relative_to(ROOT), line_no, line.strip()) for path in PLAYER_FILES for line_no, line in enumerate(path.read_text().splitlines(), 1) if literal_color.search(line)]
print("Hard-coded color literals outside design tokens:")
if colors:
    for path, line_no, line in colors:
        print(f"  {path}:{line_no}: {line}")
else:
    print("  none (0 occurrences in 7 changed player-related source files)")
require(not colors, "player-related source colors resolve through design tokens")


require("if !fullscreen || chrome.visible" not in IOS and "if chrome.visible { IOSPlayerHeader" in IOS, "portrait and fullscreen headers both obey chrome visibility")
require("if !fullscreen && chrome.visible" in IOS, "portrait fullscreen button obeys the same idle visibility")
require("if fullscreen,chrome.visible" in IOS, "fullscreen exit controls obey chrome visibility")
require(".onTapGesture { tapVideo() }" in IOS and "if fullscreen && showingTranscript { showingTranscript=false;chrome.interact() }" in IOS, "video first closes the fullscreen drawer and shows controls; later taps toggle chrome")
require("IOSCurrentSubtitle(coordinator:coordinator,blankTap:tapVideo)" in IOS and "else { blankTap?() }" in IOS, "caption blanks share the video action while word hits keep lookup priority")
require(".frame(maxWidth:.infinity,alignment:.center).accessibilityIdentifier(\"player.subtitle.overlay\")" in caption, "subtitle text block centers independently of ordinal")
require("multilineTextAlignment(.center)" in caption and "overlay(alignment:.topLeading)" in caption, "caption lines center and ordinal sits independently above")
require("modifier(IOSFullscreenControlsBackdrop())" in IOS, "fullscreen controls use a black translucent backing")
require("modifier(IOSFullscreenBackground())" in IOS and "ignoresSafeArea(fullscreen ? .container : [])" in IOS, "fullscreen has a black container and full-viewport video surface")

print("Player layout static contract checks passed")
