import SwiftUI
import AVFoundation
import LingoCore

struct IOSPlayerPage: View {
    @EnvironmentObject private var model: IOSAppModel
    @Environment(\.lingoTheme) private var theme
    let item: ContentItem
    let onBack: () -> Void
    @State private var fullscreen=false
    @State private var showingTranscript=false
    @State private var showingSettings=false
    @StateObject private var chrome=IOSVideoControlsState()
    @StateObject private var transcriptState=IOSTranscriptFollowState()
    var body: some View {
        GeometryReader { geometry in
            VStack(spacing:0) {
                if item.kind == .video {
                    IOSVideoPanel(coordinator:model.playback,fullscreen:false,chrome:chrome,exit:{ fullscreen=true },onBack:onBack,openSettings:{ showingSettings=true },transcriptState:transcriptState,showingTranscript:$showingTranscript)
                        .frame(height:geometry.size.width*9/16).clipped()
                } else {
                    IOSAudioPanel(item:item,coordinator:model.playback,onBack:onBack,openSettings:{ showingSettings=true })
                        .frame(height:geometry.size.width*9/16).clipped()
                }
                IOSPlayerFunctionBar(coordinator:model.playback,followState:transcriptState,retry:{ Task { await model.loadPlayer(item,force:true) } })
                IOSTranscript(coordinator:model.playback,followState:transcriptState).frame(maxWidth:.infinity,maxHeight:.infinity)
                IOSPlaybackControls(coordinator:model.playback).padding(.horizontal,LingoSpacing.pageHorizontal).padding(.vertical,LingoSpacing.grid)
            }.frame(maxWidth:.infinity,maxHeight:.infinity).background(theme.canvas)
        }.background(theme.canvas).navigationTitle(item.title).navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden,for:.navigationBar).toolbar(.hidden,for:.tabBar).navigationBarBackButtonHidden(true)
            .task(id:item.id) { await model.loadPlayer(item) }
            .sheet(isPresented:Binding(get:{ model.lookup?.presented == true && !fullscreen },set:{ if !$0 { model.lookup?.presented=false } }),onDismiss:{ model.lookup?.close() }) {
                if let lookup=model.lookup { IOSWordSheet(lookup:lookup) }
            }
            .sheet(isPresented:Binding(get:{showingSettings && !fullscreen},set:{showingSettings=$0})) {
                NavigationStack { IOSSettingsView() }
            }
            .fullScreenCover(isPresented:$fullscreen,onDismiss:{ IOSOrientation.landscape(false) }) {
                IOSFullscreenPlayer(coordinator:model.playback,chrome:chrome,transcriptState:transcriptState,showingTranscript:$showingTranscript,showingSettings:$showingSettings,exit:{ fullscreen=false })
            }
    }
}
struct IOSPlayerFunctionBar: View {
    @EnvironmentObject private var model: IOSAppModel
    @Environment(\.lingoTheme) private var theme
    @ObservedObject var coordinator: PlaybackCoordinator
    let retry: () -> Void
    @ObservedObject var followState: IOSTranscriptFollowState
    @ObservedObject var clock: PlaybackClock
    init(coordinator: PlaybackCoordinator,followState: IOSTranscriptFollowState,retry: @escaping () -> Void) { self.coordinator=coordinator;self.followState=followState;self.retry=retry;clock=coordinator.clock }
    var body: some View {
        HStack(spacing:LingoSpacing.elementGap) {
            if coordinator.loading || clock.buffering { ProgressView().controlSize(.small).tint(theme.brandText) }
            Button { followState.toggleEnabled() } label: {
                Label(followState.enabled ? (followState.following ? "跟随：开" : "跟随：开 · 已暂停") : "跟随：关",systemImage:followState.enabled ? "text.line.first.and.arrowtriangle.forward" : "pause.circle")
                    .font(.subheadline).frame(minHeight:44).contentShape(Rectangle())
            }.buttonStyle(.plain).foregroundStyle(theme.brandText).accessibilityLabel("逐句跟随").accessibilityValue(followState.enabled ? "开" : "关")
            if let error=coordinator.error { Text(error).font(.caption).foregroundStyle(theme.danger).lineLimit(1) }
            Spacer(minLength:0)
            Menu {
                Toggle("逐句自动跟随",isOn:$model.autoFollow)
                Toggle("查词时暂停",isOn:$model.pauseLookup)
            } label: { Label("播放偏好",systemImage:"slider.horizontal.3").font(.caption).frame(minHeight:44).contentShape(Rectangle()) }.foregroundStyle(theme.brandText)
            if coordinator.error != nil { Button("重试",action:retry).font(.caption.weight(.semibold)).foregroundStyle(theme.brandText).frame(minHeight:36).accessibilityLabel("重试播放") }
        }.dynamicTypeSize(...DynamicTypeSize.xxxLarge).padding(.horizontal,LingoSpacing.pageHorizontal).frame(height:44).background(theme.surface)
            .overlay(alignment:.bottom) { Rectangle().fill(theme.border).frame(height:1) }
    }
}
struct IOSPlaybackControls: View {
    @EnvironmentObject private var model: IOSAppModel
    @Environment(\.lingoTheme) private var theme
    @ObservedObject var coordinator: PlaybackCoordinator
    @ObservedObject var clock: PlaybackClock
    var chrome: IOSVideoControlsState?
    var fullscreenExit: (() -> Void)?
    @GestureState private var dragging=false
    @StateObject private var state: PlaybackControlState
    init(coordinator: PlaybackCoordinator,chrome: IOSVideoControlsState?=nil,fullscreenExit: (() -> Void)?=nil) { self.coordinator=coordinator;clock=coordinator.clock;self.chrome=chrome;self.fullscreenExit=fullscreenExit;_state=StateObject(wrappedValue:PlaybackControlState(coordinator:coordinator)) }
    private var fullscreen: Bool { fullscreenExit != nil }
    private var controlColor: Color { fullscreen ? theme.mediaOverlayText : theme.brandText }
    var body: some View {
        VStack(spacing:fullscreen ? 2 : LingoSpacing.grid) {
            if fullscreenExit != nil { miniProgress }
            HStack(spacing:0) {
                HStack(spacing:LingoSpacing.elementGap) {
                    IOSPlaybackRateControl(coordinator:coordinator,state:state,chrome:chrome).foregroundStyle(controlColor).tint(controlColor)
                    playerIcon("backward.end",label:"上一句") { coordinator.sentence(-1) }.disabled(!coordinator.hasSentenceNavigation)
                }.frame(width:fullscreenExit == nil ? 96 : 140,alignment:.leading)
                Spacer(minLength:0)
                Button { chrome?.interact();coordinator.toggle() } label: {
                    Image(systemName:clock.playing ? "pause.fill" : "play.fill").font(fullscreen ? .title3 : .title2).frame(width:fullscreen ? 44 : 56,height:fullscreen ? 44 : 56).foregroundStyle(fullscreenExit == nil ? theme.surface : theme.mediaOverlayText).background(fullscreenExit == nil ? theme.brandSolid : theme.transparent,in:Circle()).contentShape(Circle())
                }.buttonStyle(.plain).accessibilityLabel(clock.playing ? "暂停" : "播放").disabled(coordinator.loading || coordinator.item == nil)
                Spacer(minLength:0)
                HStack(spacing:LingoSpacing.elementGap) {
                    playerIcon("forward.end",label:"下一句") { coordinator.sentence(1) }.disabled(!coordinator.hasSentenceNavigation)
                    Button { chrome?.interact();model.cyclePlayerSubtitles() } label: {
                        VStack(spacing:0) { Image(systemName:"captions.bubble").font(.body);Text(model.playerSubtitleMode.title).font(.caption2) }.frame(width:44,height:44).contentShape(Rectangle())
                    }.buttonStyle(.plain).foregroundStyle(controlColor).accessibilityLabel("字幕循环").accessibilityValue(model.playerSubtitleMode.title)
                    if let fullscreenExit { playerIcon("arrow.down.right.and.arrow.up.left",label:"退出全屏",action:fullscreenExit) }
                }.frame(width:fullscreenExit == nil ? 96 : 140,alignment:.trailing)
            }
            if fullscreenExit == nil { miniProgress }
        }.dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
    private var miniProgress: some View {
        HStack(spacing:LingoSpacing.elementGap) {
            Text(playerTime(state.position))
            Slider(value:Binding(get:{ min(state.position,max(clock.duration,1)) },set:{ chrome?.interact();state.setPosition($0) }),in:0...max(clock.duration,1),onEditingChanged:{ editing in chrome?.holding(editing,reason:"scrub");state.editingChanged(editing) })
                .simultaneousGesture(DragGesture(minimumDistance:0).updating($dragging) { _,active,_ in active=true })
                .onChange(of:dragging) { _,active in chrome?.holding(active,reason:"scrub") }.tint(controlColor).accessibilityLabel("播放进度")
            Text(playerTime(clock.duration))
        }.font(.caption.monospacedDigit()).foregroundStyle(fullscreen ? theme.mediaOverlayText.opacity(0.9) : theme.textSecondary).frame(height:fullscreen ? 22 : 28)
    }
    private func playerIcon(_ symbol: String,label: String,action: @escaping () -> Void) -> some View {
        Button { chrome?.interact();action() } label: { Image(systemName:symbol).font(fullscreen ? .body : .title3).frame(minWidth:44,minHeight:44).contentShape(Rectangle()) }.buttonStyle(.plain).foregroundStyle(controlColor).accessibilityLabel(label)
    }
}
/// Observe the published display value at the native Menu boundary. Both responsive
/// layouts share the same state; rebuilding this menu on rate change refreshes UIKit's label.
private struct IOSPlaybackRateControl: View {
    @Environment(\.lingoTheme) private var theme
    @ObservedObject var coordinator: PlaybackCoordinator
    @ObservedObject var state: PlaybackControlState
    var chrome: IOSVideoControlsState?
    @State private var presented=false
    var body: some View {
        Group {
            if let chrome {
                Button { chrome.holding(true,reason:"rate");presented=true } label: { label }
                    .popover(isPresented:$presented) {
                        VStack { ForEach([0.5,0.75,1,1.25,1.5],id:\.self) { value in
                            Button(String(format:"%.3gx",value)) { coordinator.rate=Float(value);presented=false }.frame(minWidth:44,minHeight:44)
                        } }.padding().foregroundStyle(theme.textPrimary).tint(theme.brandText).presentationCompactAdaptation(.popover)
                    }.onChange(of:presented) { _,value in chrome.holding(value,reason:"rate") }
            } else {
                Menu { ForEach([0.5,0.75,1,1.25,1.5],id:\.self) { value in Button(String(format:"%.3gx",value)) { coordinator.rate=Float(value) } } } label: { label }.id(state.rateText)
            }
        }.accessibilityLabel(state.rateAccessibilityLabel)
    }
    private var label: some View { Text(state.rateText).font(.subheadline.weight(.semibold)).frame(minWidth:44,minHeight:44).contentShape(Rectangle()) }

}
func playerTime(_ seconds: Double) -> String {
    let value=seconds.isFinite ? max(0,Int(seconds)) : 0
    return value>=3600 ? String(format:"%d:%02d:%02d",value/3600,(value/60)%60,value%60) : String(format:"%d:%02d",value/60,value%60)
}
struct IOSPlayerHeader: View {
    @Environment(\.lingoTheme) private var theme
    let title: String
    let back: () -> Void
    let settings: () -> Void
    var body: some View {
        ZStack {
            Text(title).font(.subheadline.weight(.semibold)).lineLimit(1).padding(.horizontal,52)
            HStack {
                Button(action:back) { Image(systemName:"chevron.backward").frame(width:44,height:44).contentShape(Rectangle()) }.accessibilityLabel("返回")
                Spacer()
                Menu { Button("设置",systemImage:"gearshape",action:settings) } label: { Image(systemName:"ellipsis").frame(width:44,height:44).contentShape(Rectangle()) }.accessibilityLabel("播放菜单")
            }
        }.buttonStyle(.plain).foregroundStyle(theme.mediaOverlayText).frame(height:44).modifier(IOSMediaChrome()).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}
private struct IOSAudioPanel: View {
    @Environment(\.lingoTheme) private var theme
    let item: ContentItem
    let coordinator: PlaybackCoordinator
    let onBack: () -> Void
    let openSettings: () -> Void
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                theme.surfaceSubtle
                MediaArtwork(item:item).frame(width:geometry.size.height*0.68,height:geometry.size.height*0.68).clipShape(RoundedRectangle(cornerRadius:LingoRadius.thumbnail))
                VStack(spacing:0) {
                    IOSPlayerHeader(title:item.title,back:onBack,settings:openSettings)
                    Spacer(minLength:0)
                    IOSCurrentSubtitle(coordinator:coordinator).padding(.horizontal,LingoSpacing.elementGap)
                }
            }
        }
    }
}
struct IOSVideoPanel: View {
    @EnvironmentObject private var model: IOSAppModel
    @Environment(\.lingoTheme) private var theme
    @ObservedObject var coordinator: PlaybackCoordinator
    @ObservedObject var clock: PlaybackClock
    let fullscreen: Bool
    let exit: () -> Void
    let onBack: () -> Void
    let openSettings: () -> Void
    @ObservedObject var chrome: IOSVideoControlsState
    @ObservedObject var transcriptState: IOSTranscriptFollowState
    @Binding var showingTranscript: Bool
    init(coordinator: PlaybackCoordinator,fullscreen: Bool,chrome: IOSVideoControlsState,exit: @escaping () -> Void,onBack: @escaping () -> Void,openSettings: @escaping () -> Void,transcriptState: IOSTranscriptFollowState,showingTranscript: Binding<Bool>) {
        self.coordinator=coordinator;clock=coordinator.clock;self.fullscreen=fullscreen;self.chrome=chrome;self.exit=exit;self.onBack=onBack;self.openSettings=openSettings;self.transcriptState=transcriptState;_showingTranscript=showingTranscript
    }
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                IOSPlayerSurface(player:coordinator.player,fullscreen:fullscreen).background(fullscreen ? theme.mediaOverlayInk : theme.surfaceSubtle).ignoresSafeArea(fullscreen ? .container : []).contentShape(Rectangle()).onTapGesture { tapVideo() }.accessibilityLabel("视频画面，点按切换控制栏")
                if !clock.playing {
                    Button { chrome.interact();coordinator.toggle() } label: {
                        Image(systemName:"play.fill").font(.system(size:40)).foregroundStyle(theme.mediaOverlayText).frame(width:72,height:72).modifier(IOSMediaChrome()).contentShape(Circle())
                    }.buttonStyle(.plain).accessibilityLabel("播放视频").disabled(coordinator.loading || coordinator.item == nil)
                }
                VStack(spacing:LingoSpacing.grid) {
                    if chrome.visible { IOSPlayerHeader(title:coordinator.item?.title ?? "",back:onBack,settings:openSettings).transition(.opacity) }
                    Spacer(minLength:0)
                    // Word gestures take precedence; caption whitespace uses the video tap action.
                    IOSCurrentSubtitle(coordinator:coordinator,blankTap:tapVideo).padding(.horizontal,fullscreen ? 60 : LingoSpacing.elementGap)
                        .contentShape(Rectangle()).onTapGesture { tapVideo() }
                    if fullscreen,chrome.visible {
                        IOSPlaybackControls(coordinator:coordinator,chrome:chrome,fullscreenExit:exit)
                            .padding(.leading,max(LingoSpacing.elementGap,geometry.safeAreaInsets.leading))
                            .padding(.trailing,max(LingoSpacing.elementGap,geometry.safeAreaInsets.trailing))
                            .padding(.vertical,2).frame(maxWidth:.infinity)
                            .modifier(IOSFullscreenControlsBackdrop()).modifier(IOSMediaChrome())
                            .ignoresSafeArea(.container,edges:.horizontal)
                    }
                }
                if !fullscreen && chrome.visible {
                    VStack { Spacer();HStack { Spacer();panelButton("arrow.up.left.and.arrow.down.right",label:"视频横屏全屏",action:exit) } }.padding(LingoSpacing.grid).transition(.opacity)
                } else if chrome.visible && !showingTranscript {
                    HStack { Spacer();panelButton("list.bullet",label:"打开逐句列表") { showingTranscript=true } }.padding(LingoSpacing.elementGap)
                }
                if fullscreen,showingTranscript {
                    HStack(spacing:0) {
                        Spacer(minLength:0)
                        VStack(spacing:0) {
                            HStack { Spacer();panelButton("xmark",label:"关闭逐句列表") { showingTranscript=false } }
                            IOSTranscript(coordinator:coordinator,followState:transcriptState)
                        }.frame(width:min(420,geometry.size.width*0.48)).background(theme.surface)
                    }.transition(.move(edge:.trailing))
                }
            }.animation(.easeInOut(duration:0.2),value:chrome.visible).animation(.easeInOut(duration:0.2),value:showingTranscript)
        }.onReceive(clock.$playing.removeDuplicates()) { chrome.playing($0) }
            .onChange(of:model.lookup?.presented == true,initial:true) { _,value in chrome.lookup(value) }
            .onChange(of:showingTranscript) { _,value in chrome.holding(value,reason:"transcript") }
    }
    private func tapVideo() {
        if fullscreen && showingTranscript { showingTranscript=false;chrome.interact() }
        else { chrome.toggle() }
    }
    private func panelButton(_ symbol: String,label: String,action: @escaping () -> Void) -> some View {
        IOSMediaIconButton(symbol:symbol,label:label) { chrome.interact();action() }
    }
}
/// One position selects one bilingual record, including its ordinal and lookup source.
struct IOSPlayerSubtitleFrame {
    let index: Int?
    let cue: BilingualCue?
    init(position: Double,cues: [BilingualCue]) {
        index=position.isFinite ? SubtitleTimeline.activeIndex(at:Int((position*1000).rounded()),in:cues) : nil
        cue=index.map { cues[$0] }
    }
}
struct IOSMediaChrome: ViewModifier {
    @Environment(\.lingoTheme) private var theme
    func body(content: Content) -> some View { content.background(theme.transparent).shadow(color:theme.mediaOverlayInk.opacity(0.65),radius:1,x:0,y:1) }
}
struct IOSMediaIconButton: View {
    @Environment(\.lingoTheme) private var theme
    let symbol: String
    let label: String
    let action: () -> Void
    var body: some View { Button(action:action) { Image(systemName:symbol).frame(width:44,height:44).foregroundStyle(theme.mediaOverlayText).contentShape(Circle()) }.buttonStyle(.plain).modifier(IOSMediaChrome()).accessibilityLabel(label) }
}
struct IOSCaptionBackdrop: ViewModifier {
    @Environment(\.lingoTheme) private var theme
    static let opacity=0.65
    static let cornerRadius: CGFloat=0
    func body(content: Content) -> some View { content.padding(LingoSpacing.grid).background(theme.mediaOverlayInk.opacity(Self.opacity),in:Rectangle()) }
}
struct IOSFullscreenControlsBackdrop: ViewModifier {
    @Environment(\.lingoTheme) private var theme
    static let opacity=0.65
    func body(content: Content) -> some View { content.background(theme.mediaOverlayInk.opacity(Self.opacity).ignoresSafeArea(edges:[.horizontal,.bottom])) }
}
struct IOSFullscreenBackground: ViewModifier {
    @Environment(\.lingoTheme) private var theme
    func body(content: Content) -> some View { content.background(theme.mediaOverlayInk.ignoresSafeArea()).statusBarHidden().persistentSystemOverlays(.hidden) }
}
struct IOSCurrentSubtitle: View {
    @EnvironmentObject private var model: IOSAppModel
    @Environment(\.lingoTheme) private var theme
    @ObservedObject var coordinator: PlaybackCoordinator
    @ObservedObject var clock: PlaybackClock
    init(coordinator: PlaybackCoordinator,blankTap: (() -> Void)?=nil) { self.coordinator=coordinator;clock=coordinator.clock;self.blankTap=blankTap }
    var blankTap: (() -> Void)?=nil
    var body: some View {
        let frame=IOSPlayerSubtitleFrame(position:clock.position,cues:coordinator.cues)
        if let cue=frame.cue,let index=frame.index,(model.playerEnglish && !cue.english.isEmpty) || (model.playerChinese && !cue.chinese.isEmpty) {
            VStack(alignment:.center,spacing:LingoSpacing.grid) {
                if model.playerEnglish,!cue.english.isEmpty { IOSSubtitleWords(cue:cue,style:.media,blankTap:blankTap) }
                if model.playerChinese,!cue.chinese.isEmpty { Text(cue.chinese).font(.subheadline).foregroundStyle(theme.mediaOverlayText) }
            }.multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true).modifier(IOSCaptionBackdrop()).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .overlay(alignment:.topLeading) { IOSCueBadge(number:index+1,media:true).offset(y:-20) }
                .padding(.top,20)
                .frame(maxWidth:.infinity,alignment:.center).accessibilityIdentifier("player.subtitle.overlay")
        }
    }
}
private struct IOSCueBadge: View {
    @Environment(\.lingoTheme) private var theme
    let number: Int
    var media=false
    var body: some View { Text(String(number)).font(.caption2.monospacedDigit().weight(.semibold)).padding(.horizontal,LingoSpacing.grid).frame(minHeight:20).foregroundStyle(media ? theme.mediaOverlayText : theme.brandText).background(media ? theme.transparent : theme.brandSoft,in:Capsule()) }
}
struct IOSFullscreenPlayer: View {
    @EnvironmentObject private var model: IOSAppModel
    let coordinator: PlaybackCoordinator
    @ObservedObject var chrome: IOSVideoControlsState
    @ObservedObject var transcriptState: IOSTranscriptFollowState
    @Binding var showingTranscript: Bool
    @Binding var showingSettings: Bool
    let exit: () -> Void
    var body: some View {
        IOSVideoPanel(coordinator:coordinator,fullscreen:true,chrome:chrome,exit:exit,onBack:exit,openSettings:{showingSettings=true},transcriptState:transcriptState,showingTranscript:$showingTranscript)
            .modifier(IOSFullscreenBackground())
            .onAppear { IOSOrientation.landscape(true);chrome.holding(showingTranscript,reason:"transcript") }
            .onDisappear { IOSOrientation.landscape(false);chrome.holding(false,reason:"transcript") }
            .sheet(isPresented:Binding(get:{model.lookup?.presented == true},set:{if !$0 {model.lookup?.presented=false}}),onDismiss:{model.lookup?.close()}) { if let lookup=model.lookup { IOSWordSheet(lookup:lookup) } }
            .sheet(isPresented:$showingSettings) { NavigationStack { IOSSettingsView() } }
    }
}
private final class PlayerLayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}
struct IOSPlayerSurface: UIViewRepresentable {
    @Environment(\.lingoTheme) private var theme
    let player: AVPlayer
    var fullscreen=false
    func makeUIView(context: Context) -> UIView { let view=PlayerLayerView();view.playerLayer.videoGravity = .resizeAspect;view.playerLayer.player=player;view.backgroundColor=UIColor(fullscreen ? theme.mediaOverlayInk : theme.surfaceSubtle);return view }
    func updateUIView(_ view: UIView,context: Context) { (view as? PlayerLayerView)?.playerLayer.player=player;view.backgroundColor=UIColor(fullscreen ? theme.mediaOverlayInk : theme.surfaceSubtle) }
    static func dismantleUIView(_ view: UIView,coordinator: ()) { (view as? PlayerLayerView)?.playerLayer.player=nil }
}

@MainActor final class IOSTranscriptFollowState: ObservableObject {
    @Published var following=true
    @Published private(set) var enabled=true
    func setEnabled(_ value: Bool) { enabled=value;if value { following=true } }
    func toggleEnabled() { setEnabled(!enabled) }
    var shouldFollow: Bool { enabled && following }
}
enum IOSTranscriptFollowMotion {
    static let duration=0.25
}
/// The retained index is presentation only; captions and playback keep their original timelines.
struct IOSTranscriptFrame {
    let index: Int?
    static func index(position: Double,cues: [BilingualCue]) -> Int? {
        guard position.isFinite else { return nil }
        let ms=Int((position*1000).rounded())
        if let active=SubtitleTimeline.activeIndex(at:ms,in:cues) { return active }
        guard let previous=cues.lastIndex(where:{$0.endMs<=ms}),previous+1<cues.count,ms<cues[previous+1].startMs else { return nil }
        return previous
    }
    init(position: Double,cues: [BilingualCue]) { index=Self.index(position:position,cues:cues) }
    static func progress(position: Double,cue: BilingualCue) -> Double {
        guard position.isFinite,cue.endMs>cue.startMs else { return 0 }
        return min(1,max(0,(position*1000-Double(cue.startMs))/Double(cue.endMs-cue.startMs)))
    }
}
struct IOSTranscript: View {
    @EnvironmentObject private var model: IOSAppModel
    @Environment(\.lingoTheme) private var theme
    @ObservedObject var coordinator: PlaybackCoordinator
    private let clock: PlaybackClock
    @ObservedObject var followState: IOSTranscriptFollowState
    init(coordinator: PlaybackCoordinator,followState: IOSTranscriptFollowState) { self.coordinator=coordinator;clock=coordinator.clock;self.followState=followState }
    var body: some View {
        VStack(alignment:.leading,spacing:LingoSpacing.grid) {
            if coordinator.cues.isEmpty { EmptyState(title:"暂无可用字幕",detail:"仍可使用播放控制。",symbol:"captions.bubble").padding(LingoSpacing.pageHorizontal);Spacer() }
            else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment:.leading,spacing:LingoSpacing.grid) {
                            ForEach(Array(coordinator.cues.enumerated()),id:\.element.id) { index,cue in
                                IOSTranscriptRow(cue:cue,index:index,coordinator:coordinator)
                            }
                        }.padding(.horizontal,LingoSpacing.pageHorizontal).padding(.bottom,LingoSpacing.elementGap)
                    }.overlay(alignment:.topTrailing) {
                        if followState.enabled && !followState.following { Button("回到当前句") { followState.following=true }.font(.caption).padding(LingoSpacing.elementGap).background(theme.surface,in:Capsule()) }
                    }.simultaneousGesture(DragGesture(minimumDistance:4).onChanged { _ in followState.following=false })
                        .onReceive(clock.$cueIndex.removeDuplicates()) { index in follow(proxy,index:index) }
                        .onChange(of:followState.following) { _,value in
                            if value { follow(proxy,index:IOSTranscriptFrame.index(position:clock.position,cues:coordinator.cues)) }
                        }
                        .onChange(of:followState.enabled) { _,value in
                            if value { follow(proxy,index:IOSTranscriptFrame.index(position:clock.position,cues:coordinator.cues)) }
                        }
                        .onChange(of:model.autoFollow) { _,value in
                            followState.setEnabled(value)
                            if value { follow(proxy,index:IOSTranscriptFrame.index(position:clock.position,cues:coordinator.cues)) }
                        }
                }
            }
        }
    }
    private func follow(_ proxy: ScrollViewProxy,index: Int?) {
        guard followState.shouldFollow,let index,coordinator.cues.indices.contains(index) else { return }
        withAnimation(.easeInOut(duration:IOSTranscriptFollowMotion.duration)) { proxy.scrollTo(coordinator.cues[index].id,anchor:.center) }
    }
}
struct IOSTranscriptRow: View {
    @Environment(\.lingoTheme) private var theme
    let cue: BilingualCue
    let index: Int
    let coordinator: PlaybackCoordinator
    @State private var isCurrent: Bool
    @ScaledMetric(relativeTo:.body) private var chineseSize: CGFloat=15
    init(cue: BilingualCue,index: Int,coordinator: PlaybackCoordinator) { self.cue=cue;self.index=index;self.coordinator=coordinator;_isCurrent=State(initialValue:IOSTranscriptFrame.index(position:coordinator.clock.position,cues:coordinator.cues) == index) }
    // No subtitle preference enters this row: the transcript always renders both fields.
    var body: some View {
        VStack(alignment:.leading,spacing:LingoSpacing.grid) {
            HStack(spacing:LingoSpacing.grid) { IOSCueBadge(number:index+1);Text("- "+playerTime(Double(cue.startMs)/1000)).font(.caption.monospacedDigit()).foregroundStyle(theme.textSecondary) }.allowsHitTesting(false)
            if !cue.english.isEmpty { IOSSubtitleWords(cue:cue,style:isCurrent ? .currentTranscript : .transcript,blankTap:{ coordinator.seek(Double(cue.startMs)/1000) }) }
            if !cue.chinese.isEmpty { Text(cue.chinese).font(.system(size:chineseSize)).tracking(-0.2).foregroundStyle(isCurrent ? theme.playerCurrentText : theme.textSecondary).allowsHitTesting(false) }
        }.padding(LingoSpacing.elementGap).frame(maxWidth:.infinity,alignment:.leading)
            .background {
                IOSTranscriptBackground(clock:coordinator.clock,cues:coordinator.cues,cue:cue,index:index,rate:coordinator.rate)
                    .contentShape(RoundedRectangle(cornerRadius:LingoRadius.card)).onTapGesture { coordinator.seek(Double(cue.startMs)/1000) }
            }.id(cue.id)
            .onReceive(coordinator.clock.$position.map { IOSTranscriptFrame.index(position:$0,cues:coordinator.cues) }.removeDuplicates()) { isCurrent=$0 == index }
    }
}
private struct IOSTranscriptBackground: View {
    @Environment(\.lingoTheme) private var theme
    @ObservedObject var clock: PlaybackClock
    let cues: [BilingualCue]
    // A departing row can outlive the coordinator's timeline during a media switch.
    let cue: BilingualCue
    let index: Int
    let rate: Float
    var body: some View {
        let current=IOSTranscriptFrame.index(position:clock.position,cues:cues) == index
        let fraction=current ? IOSTranscriptFrame.progress(position:clock.position,cue:cue) : 0
        let remaining=current ? max(0,Double(cue.endMs)/1000-clock.position)/Double(max(rate,0.01)) : 0
        IOSProgressFill(fraction:fraction,remaining:remaining,playing:current && clock.playing && !clock.buffering && !clock.seeking,active:current,resetRevision:clock.seekRevision,base:theme.surfaceSubtle,fill:theme.brandSoft)
    }
}
struct IOSProgressFill: UIViewRepresentable {
    let fraction: Double
    let remaining: Double
    let playing: Bool
    var active=true
    var resetRevision=0
    let base: Color
    let fill: Color
    func makeUIView(context: Context) -> IOSProgressFillView { IOSProgressFillView() }
    func updateUIView(_ view: IOSProgressFillView,context: Context) { view.configure(fraction:fraction,remaining:remaining,playing:playing,base:UIColor(base),color:UIColor(fill),active:active,resetRevision:resetRevision) }
}
final class IOSProgressFillView: UIView {
    let fill=CALayer()
    private var fraction=0.0,remaining=0.0,playing=false
    private var active=true,configured=false,resetRevision=0
    private var frozenFraction=0.0,animationStart=0.0,animationDuration=0.0
    private var drawnSize=CGSize.zero
    override init(frame: CGRect) { super.init(frame:frame);layer.cornerRadius=LingoRadius.card;layer.masksToBounds=true;fill.anchorPoint = .zero;layer.addSublayer(fill);isUserInteractionEnabled=false }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    func configure(fraction: Double,remaining: Double,playing: Bool,base: UIColor,color: UIColor,active: Bool=true,resetRevision: Int=0) {
        let reset = !configured || self.resetRevision != resetRevision || self.active != active
        let changed = self.fraction != fraction || self.remaining != remaining || self.playing != playing
        let visual=visibleFraction()
        self.fraction=fraction;self.remaining=remaining;self.playing=playing;self.active=active;self.resetRevision=resetRevision;configured=true
        backgroundColor=base
        CATransaction.begin();CATransaction.setDisableActions(true);fill.backgroundColor=color.cgColor;CATransaction.commit()
        guard reset || changed else { return }
        let target=min(1,max(0,fraction))
        if reset || !active { frozenFraction=active ? target : 0 }
        else { frozenFraction=max(target,visual) }
        drawProgress()
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        if drawnSize != bounds.size { frozenFraction=visibleFraction();drawProgress() }
    }
    private func visibleFraction() -> Double {
        guard playing,animationDuration>0 else { return frozenFraction }
        if let presentation=fill.presentation(),drawnSize.width>0 { return min(1,max(0,presentation.bounds.width/drawnSize.width)) }
        return min(1,frozenFraction+(1-frozenFraction)*max(0,CACurrentMediaTime()-animationStart)/animationDuration)
    }
    private func drawProgress() {
        drawnSize=bounds.size;fill.removeAllAnimations()
        // Continue from the displayed width between clock ticks. A seek revision
        // explicitly discards that continuity for both arriving and departing rows.
        animationDuration=playing && active && fraction<1 ? max(0,remaining)*(1-frozenFraction)/(1-fraction) : 0
        animationStart=CACurrentMediaTime()
        let start=bounds.width*frozenFraction
        CATransaction.begin();CATransaction.setDisableActions(true);fill.position = .zero;fill.bounds=CGRect(x:0,y:0,width:animationDuration>0 ? bounds.width : start,height:bounds.height);CATransaction.commit()
        if animationDuration>0,bounds.width>0 {
            let animation=CABasicAnimation(keyPath:"bounds.size.width")
            animation.fromValue=start;animation.toValue=bounds.width;animation.duration=animationDuration
            animation.beginTime=fill.convertTime(animationStart,from:nil);animation.timingFunction=CAMediaTimingFunction(name:.linear)
            fill.add(animation,forKey:"cue-progress")
        }
    }
}
private struct WordBoundsKey: PreferenceKey {
    static var defaultValue: [Int:Anchor<CGRect>]=[:]
    static func reduce(value: inout [Int:Anchor<CGRect>],nextValue: () -> [Int:Anchor<CGRect>]) { value.merge(nextValue(),uniquingKeysWith:{ _,new in new }) }
}
enum IOSWordHitTarget {
    static let tolerance: CGFloat=2
    static func closest(to point: CGPoint,frames: [Int:CGRect]) -> Int? {
        frames.filter {
            let rect=$0.value.insetBy(dx:-tolerance,dy:-tolerance)
            return point.x>=rect.minX && point.x<=rect.maxX && point.y>=rect.minY && point.y<=rect.maxY
        }.min { lhs,rhs in
            func distance(_ rect: CGRect) -> CGFloat {
                let dx=max(rect.minX-point.x,0,point.x-rect.maxX),dy=max(rect.minY-point.y,0,point.y-rect.maxY)
                return dx*dx+dy*dy
            }
            let a=distance(lhs.value),b=distance(rhs.value)
            return a == b ? lhs.key<rhs.key : a<b
        }?.key
    }
}
enum IOSSubtitleWordStyle { case standard, transcript, currentTranscript, media }
struct IOSSubtitleWords: View {
    @EnvironmentObject private var model: IOSAppModel
    @Environment(\.lingoTheme) private var theme
    let cue: BilingualCue
    var style=IOSSubtitleWordStyle.standard
    var blankTap: (() -> Void)?=nil
    @ScaledMetric(relativeTo:.body) private var transcriptSize: CGFloat=17
    private var color: Color { switch style { case .currentTranscript: theme.playerCurrentText;case .media: theme.mediaOverlayText;default: theme.textPrimary } }
    private var textFont: Font { style == .transcript || style == .currentTranscript ? .system(size:transcriptSize) : .subheadline }

    var body: some View {
        WordFlow(spacing:0,fitContent:style == .media,centerRows:style == .media) {
            ForEach(SubtitleTokenizer.tokens(cue.english)) { token in
                if token.isWord {
                    Text(token.text).font(textFont).tracking(style == .transcript || style == .currentTranscript ? -0.2 : 0).foregroundStyle(color)
                        .background(selected(token) ? theme.brandSoft : theme.transparent)
                        .anchorPreference(key:WordBoundsKey.self,value:.bounds) { [token.id:$0] }
                        .accessibilityLabel("查词 \(token.text)").accessibilityAddTraits(.isButton)
                        .accessibilityAction { select(token.id) }
                } else { Text(token.text).font(textFont).tracking(style == .transcript || style == .currentTranscript ? -0.2 : 0).foregroundStyle(color) }
            }
        }.overlayPreferenceValue(WordBoundsKey.self) { anchors in
            GeometryReader { geometry in
                let frames=anchors.mapValues { geometry[$0] }
                // Route unmatched points to the same row/video action. A transparent
                // SwiftUI sentence overlay does not reliably pass them to siblings.
                theme.transparent.contentShape(Rectangle()).onTapGesture { point in
                    if let offset=IOSWordHitTarget.closest(to:point,frames:frames) { select(offset) }
                    else { blankTap?() }
                }.accessibilityHidden(true)
            }
        }
    }
    private func select(_ offset: Int) { Task { await model.lookup?.select(cue:cue,offset:offset,pause:model.pauseLookup) } }
    private func selected(_ token: SubtitleToken) -> Bool { model.lookup?.presented == true && model.lookup?.cue?.id == cue.id && NSLocationInRange(token.id,model.lookup?.range ?? NSRange(location:0,length:0)) }
}
/// Native layout preserves token offsets; the sentence overlay owns pointer hit testing.
struct WordFlow: Layout {
    var spacing: CGFloat
    var rowSpacing: CGFloat=1.5
    var fitContent=false
    var centerRows=false
    func sizeThatFits(proposal: ProposedViewSize,subviews: Subviews,cache: inout ()) -> CGSize { arrange(width:proposal.width ?? 320,subviews:subviews).size }
    func placeSubviews(in bounds: CGRect,proposal: ProposedViewSize,subviews: Subviews,cache: inout ()) {
        let result=arrange(width:bounds.width,subviews:subviews)
        for (index,point) in result.points.enumerated() { subviews[index].place(at:CGPoint(x:bounds.minX+point.x,y:bounds.minY+point.y),proposal:ProposedViewSize(width:min(bounds.width,subviews[index].sizeThatFits(.unspecified).width),height:nil)) }
    }
    private func arrange(width: CGFloat,subviews: Subviews) -> (size:CGSize,points:[CGPoint]) {
        var x: CGFloat=0,y: CGFloat=0,row: CGFloat=0,longest: CGFloat=0,points: [CGPoint]=[]
        var rows: [(range:Range<Int>,width:CGFloat)]=[],rowStart=0
        for view in subviews {
            let natural=view.sizeThatFits(.unspecified)
            let size=view.sizeThatFits(ProposedViewSize(width:min(width,natural.width),height:nil))
            if x>0,x+size.width>width {
                rows.append((rowStart..<points.count,max(0,x-spacing)));rowStart=points.count
                x=0;y+=row+rowSpacing;row=0
            }
            points.append(CGPoint(x:x,y:y));x+=size.width+spacing;longest=max(longest,x-spacing);row=max(row,size.height)
        }
        rows.append((rowStart..<points.count,max(0,x-spacing)))
        let resultWidth=fitContent ? longest : width
        if centerRows { for line in rows { for index in line.range { points[index].x+=(resultWidth-line.width)/2 } } }
        return (CGSize(width:resultWidth,height:y+row),points)
    }
}

/// Presentation only: the shared coordinator remains the sole playback authority.
@MainActor final class IOSVideoControlsState: ObservableObject {
    @Published private(set) var visible=true
    private(set) var deadline: TimeInterval?
    private var isPlaying=false,lookupOpen=false
    private var holds: Set<String>=[]
    private var held: Bool { !holds.isEmpty }
    private var timer: Task<Void,Never>?
    private let now: () -> TimeInterval
    init(now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) { self.now=now }
    func playing(_ value: Bool) { guard value != isPlaying else { return };isPlaying=value;interact() }
    func holding(_ value: Bool,reason: String="control") { if value { holds.insert(reason) } else { holds.remove(reason) };interact() }
    func lookup(_ value: Bool) { guard value != lookupOpen else { return };lookupOpen=value;interact() }
    func toggle() {
        if !isPlaying || lookupOpen || !holds.subtracting(["transcript"]).isEmpty { interact();return }
        if visible { timer?.cancel();deadline=nil;visible=false } else { interact() }
    }
    func interact() {
        timer?.cancel();visible=true;deadline=nil
        guard isPlaying,!held,!lookupOpen else { return }
        let target=now()+3;deadline=target
        timer=Task { [weak self] in
            do { try await Task.sleep(for:.seconds(3)) } catch { return }
            guard let self,self.deadline == target else { return };self.expire(at:self.now())
        }
    }
    func expire(at time: TimeInterval) {
        guard let deadline,time>=deadline,isPlaying,!held,!lookupOpen else { return }
        visible=false;self.deadline=nil
    }
}
