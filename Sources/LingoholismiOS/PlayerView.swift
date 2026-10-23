import SwiftUI
import AVFoundation
import LingoCore

struct IOSPlayerPage: View {
    @EnvironmentObject private var model: IOSAppModel
    @Environment(\.lingoTheme) private var theme
    let item: ContentItem
    @State private var section="字幕"
    @State private var fullscreen=false
    @StateObject private var chrome=IOSVideoControlsState()
    var body: some View {
        GeometryReader { geometry in
        VStack(spacing:0) {
            if item.kind == .video {
                IOSVideoPanel(coordinator:model.playback,fullscreen:false,chrome:chrome,exit:{ fullscreen=true })
                    .frame(height:geometry.size.width*9/16).clipped().fixedSize(horizontal:false,vertical:true)
            } else {
                HStack(spacing:LingoSpacing.cardPadding) {
                    MediaArtwork(item:item).frame(width:96,height:96).clipShape(RoundedRectangle(cornerRadius:LingoRadius.thumbnail))
                    VStack(alignment:.leading,spacing:LingoSpacing.elementGap) { Text(item.title).font(.headline).lineLimit(3);ContentMetadata(item:item) }
                    Spacer(minLength:0)
                }.padding(LingoSpacing.pageHorizontal)
            }
            if item.kind != .video || chrome.visible {
                IOSPlaybackControls(coordinator:model.playback,fullscreen:item.kind == .video ? { fullscreen=true } : nil,chrome:item.kind == .video ? chrome : nil)
                    .padding(.horizontal,LingoSpacing.pageHorizontal).transition(.opacity)
            }
            if item.kind == .video { IOSCurrentSubtitle(coordinator:model.playback) }
            PlayerStatus(coordinator:model.playback,retry:{ Task { await model.loadPlayer(item,force:true) } })
            Picker("学习内容",selection:$section) { Text("字幕").tag("字幕");Text("笔记").tag("笔记") }
                .pickerStyle(.segmented).padding(LingoSpacing.pageHorizontal)
            if section == "字幕" { IOSTranscript(coordinator:model.playback) }
            else { IOSNotes(coordinator:model.playback) }
        }.animation(.easeInOut(duration:0.2),value:chrome.visible)
        }.background(theme.canvas).navigationTitle(item.title).navigationBarTitleDisplayMode(.inline)
            .task(id:item.id) { await model.loadPlayer(item) }
            .sheet(isPresented:Binding(get:{ model.lookup?.presented == true && !fullscreen },set:{ if !$0 { model.lookup?.presented=false } }),onDismiss:{ model.lookup?.close() }) {
                if let lookup=model.lookup { IOSWordSheet(lookup:lookup) }
            }
            .fullScreenCover(isPresented:$fullscreen,onDismiss:{ IOSOrientation.landscape(false) }) {
                IOSFullscreenPlayer(coordinator:model.playback,chrome:chrome,exit:{ fullscreen=false })
            }
    }
}
private struct PlayerStatus: View {
    @Environment(\.lingoTheme) private var theme
    @ObservedObject var coordinator: PlaybackCoordinator
    let retry: () -> Void
    @ObservedObject var clock: PlaybackClock
    init(coordinator: PlaybackCoordinator,retry: @escaping () -> Void) { self.coordinator=coordinator;self.retry=retry;clock=coordinator.clock }
    var body: some View {
        if clock.buffering { ProgressView("正在缓冲…").tint(theme.brandText).padding(LingoSpacing.elementGap) }
        if coordinator.loading { ProgressView("正在打开媒体…").tint(theme.brandText).padding(LingoSpacing.elementGap) }
        if let error=coordinator.error {
            HStack { Text(error).font(.caption).foregroundStyle(theme.danger);Button("重试",action:retry).buttonStyle(LingoButtonStyle()) }.padding(.horizontal,LingoSpacing.pageHorizontal)
        }
    }
}
struct IOSPlaybackControls: View {
    @EnvironmentObject private var model: IOSAppModel
    @Environment(\.lingoTheme) private var theme
    @ObservedObject var coordinator: PlaybackCoordinator
    @ObservedObject var clock: PlaybackClock
    var fullscreen: (() -> Void)?
    var chrome: IOSVideoControlsState?
    @State private var captions=false
    @GestureState private var dragging=false
    @StateObject private var state: PlaybackControlState
    init(coordinator: PlaybackCoordinator,fullscreen: (() -> Void)?=nil,chrome: IOSVideoControlsState?=nil) { self.coordinator=coordinator;clock=coordinator.clock;self.fullscreen=fullscreen;self.chrome=chrome;_state=StateObject(wrappedValue:PlaybackControlState(coordinator:coordinator)) }
    var body: some View {
        VStack(spacing:LingoSpacing.elementGap) {
            Slider(value:Binding(get:{ min(state.position,max(clock.duration,1)) },set:{ chrome?.interact();state.setPosition($0) }),in:0...max(clock.duration,1),onEditingChanged:state.editingChanged)
                .simultaneousGesture(DragGesture(minimumDistance:0).updating($dragging) { _,active,_ in active=true })
                .onChange(of:dragging) { _,active in chrome?.holding(active) }
                .tint(theme.brandText).accessibilityLabel("播放进度")
            HStack {
                Text(playerTime(state.position));Spacer();Text(playerTime(clock.duration))
            }.font(.caption.monospacedDigit()).foregroundStyle(theme.textSecondary)
            ViewThatFits(in:.horizontal) {
                controlRow
                VStack { transport;options }
            }
        }
    }
    private var controlRow: some View { HStack(spacing:LingoSpacing.elementGap) { transport;Spacer(minLength:0);options } }
    private var transport: some View {
        HStack(spacing:LingoSpacing.elementGap) {
            playerIcon("backward.end",label:"上一句") { coordinator.sentence(-1) }.disabled(!coordinator.hasSentenceNavigation)
            Button { chrome?.interact();coordinator.toggle() } label: {
                Image(systemName:clock.playing ? "pause.fill" : "play.fill").font(.title2)
                    .frame(minWidth:52,minHeight:52).foregroundStyle(theme.surface)
                    .background(theme.brandSolid,in:Circle()).contentShape(Circle())
            }.buttonStyle(.plain).accessibilityLabel(clock.playing ? "暂停" : "播放")
            playerIcon("forward.end",label:"下一句") { coordinator.sentence(1) }.disabled(!coordinator.hasSentenceNavigation)
        }.disabled(coordinator.loading || coordinator.item == nil)
    }
    private var options: some View {
        HStack(spacing:0) {
            IOSPlaybackRateControl(coordinator:coordinator,state:state,chrome:chrome)
            if let chrome {
                Button { chrome.holding(true);captions=true } label: { Image(systemName:"captions.bubble").font(.title3).frame(minWidth:44,minHeight:44) }.accessibilityLabel("字幕开关")
                    .popover(isPresented:$captions) {
                        VStack { Toggle("英文字幕",isOn:$model.playerEnglish);Toggle("中文字幕",isOn:$model.playerChinese) }.padding().presentationCompactAdaptation(.popover)
                    }.onChange(of:captions) { _,value in chrome.holding(value) }
            } else {
                Menu { Toggle("英文字幕",isOn:$model.playerEnglish);Toggle("中文字幕",isOn:$model.playerChinese) } label: { Image(systemName:"captions.bubble").font(.title3).frame(minWidth:44,minHeight:44) }.accessibilityLabel("字幕开关")
            }
            if let fullscreen { playerIcon("arrow.up.left.and.arrow.down.right",label:"视频横屏全屏",action:fullscreen) }
        }.foregroundStyle(theme.brandText)
    }
    private func playerIcon(_ symbol: String,label: String,action: @escaping () -> Void) -> some View {
        Button { chrome?.interact();action() } label: { Image(systemName:symbol).font(.title3).frame(minWidth:44,minHeight:44).contentShape(Rectangle()) }.buttonStyle(.plain).foregroundStyle(theme.brandText).accessibilityLabel(label)
    }
}
/// Observe the published display value at the native Menu boundary. Both responsive
/// layouts share the same state; rebuilding this menu on rate change refreshes UIKit's label.
private struct IOSPlaybackRateControl: View {
    @ObservedObject var coordinator: PlaybackCoordinator
    @ObservedObject var state: PlaybackControlState
    var chrome: IOSVideoControlsState?
    @State private var presented=false
    var body: some View {
        Group {
            if let chrome {
                Button { chrome.holding(true);presented=true } label: { label }
                    .popover(isPresented:$presented) {
                        VStack { ForEach([0.5,0.75,1,1.25,1.5],id:\.self) { value in
                            Button(String(format:"%.3gx",value)) { coordinator.rate=Float(value);presented=false }.frame(minWidth:44,minHeight:44)
                        } }.padding().presentationCompactAdaptation(.popover)
                    }.onChange(of:presented) { _,value in chrome.holding(value) }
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
struct IOSVideoPanel: View {
    @EnvironmentObject private var model: IOSAppModel
    @Environment(\.lingoTheme) private var theme
    @ObservedObject var coordinator: PlaybackCoordinator
    @ObservedObject var clock: PlaybackClock
    let fullscreen: Bool
    let exit: () -> Void
    @ObservedObject var chrome: IOSVideoControlsState
    init(coordinator: PlaybackCoordinator,fullscreen: Bool,chrome: IOSVideoControlsState,exit: @escaping () -> Void) { self.coordinator=coordinator;clock=coordinator.clock;self.fullscreen=fullscreen;self.chrome=chrome;self.exit=exit }
    var body: some View {
        ZStack {
            IOSPlayerSurface(player:coordinator.player).background(theme.textPrimary)
                .contentShape(Rectangle()).onTapGesture { chrome.toggle() }
                .accessibilityLabel("视频画面，点按切换控制栏")
            VStack {
                if fullscreen,chrome.visible {
                    HStack { Button("退出全屏",systemImage:"arrow.down.right.and.arrow.up.left") { chrome.interact();exit() }.buttonStyle(LingoButtonStyle());Spacer();Text(coordinator.item?.title ?? "").font(.headline).lineLimit(1) }.padding(LingoSpacing.cardPadding).background(theme.surface.opacity(0.96))
                }
                Spacer(minLength:0)
                if fullscreen { IOSCurrentSubtitle(coordinator:coordinator).padding(.horizontal,LingoSpacing.elementGap) }
                if fullscreen,chrome.visible {
                    IOSPlaybackControls(coordinator:coordinator,chrome:chrome).padding(LingoSpacing.cardPadding).background(theme.surface.opacity(0.96))
                }
            }.padding(fullscreen ? LingoSpacing.cardGap : LingoSpacing.elementGap)
        }.animation(.easeInOut(duration:0.2),value:chrome.visible)
            .onReceive(clock.$playing.removeDuplicates()) { chrome.playing($0) }
            .onChange(of:model.lookup?.presented == true,initial:true) { _,value in chrome.lookup(value) }

    }
}
/// The portrait subtitle band lives outside AVPlayerLayer; fullscreen alone overlays it.
struct IOSCurrentSubtitle: View {
    @ScaledMetric(relativeTo:.subheadline) private var lineHeight: CGFloat=22
    @EnvironmentObject private var model: IOSAppModel
    @Environment(\.lingoTheme) private var theme
    @ObservedObject var coordinator: PlaybackCoordinator
    @ObservedObject var clock: PlaybackClock
    init(coordinator: PlaybackCoordinator) { self.coordinator=coordinator;clock=coordinator.clock }
    var body: some View {
        VStack(alignment:.leading,spacing:4) {
            ScrollView {
                if model.playerEnglish,let index=SubtitleTimeline.activeIndex(at:Int(clock.position*1000),in:coordinator.cues) {
                    IOSSubtitleWords(cue:coordinator.cues[index]).id(coordinator.cues[index].id)
                }
            }.scrollIndicators(.hidden).frame(height:lineHeight*3)
            ScrollView {
                if model.playerChinese,let index=SubtitleTimeline.activeIndex(at:Int(clock.position*1000),in:coordinator.chineseCues) {
                    Text(coordinator.chineseCues[index].chinese).font(.subheadline).lineSpacing(1.5).foregroundStyle(theme.textPrimary).frame(maxWidth:.infinity,alignment:.leading).id(coordinator.chineseCues[index].id)
                }
            }.scrollIndicators(.hidden).frame(height:lineHeight*2)
        }.padding(.horizontal,LingoSpacing.elementGap).frame(maxWidth:.infinity).frame(height:lineHeight*5+4).fixedSize(horizontal:false,vertical:true)
            .background(theme.surface.opacity(0.96)).accessibilityElement(children:.contain).accessibilityIdentifier("player.subtitle.band")

    }
}
struct IOSFullscreenPlayer: View {
    @EnvironmentObject private var model: IOSAppModel
    @Environment(\.lingoTheme) private var theme
    let coordinator: PlaybackCoordinator
    @ObservedObject var chrome: IOSVideoControlsState
    let exit: () -> Void
    var body: some View {
        IOSVideoPanel(coordinator:coordinator,fullscreen:true,chrome:chrome,exit:exit).background(theme.textPrimary)
            .onAppear { IOSOrientation.landscape(true) }
            .onDisappear { IOSOrientation.landscape(false) }
            .sheet(isPresented:Binding(get:{model.lookup?.presented == true},set:{if !$0 {model.lookup?.presented=false}}),onDismiss:{model.lookup?.close()}) {
                if let lookup=model.lookup { IOSWordSheet(lookup:lookup) }
            }
    }
}
private final class PlayerLayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}
struct IOSPlayerSurface: UIViewRepresentable {
    let player: AVPlayer
    func makeUIView(context: Context) -> UIView { let view=PlayerLayerView();view.playerLayer.videoGravity = .resizeAspect;view.playerLayer.player=player;return view }
    func updateUIView(_ view: UIView,context: Context) { (view as? PlayerLayerView)?.playerLayer.player=player }
    static func dismantleUIView(_ view: UIView,coordinator: ()) { (view as? PlayerLayerView)?.playerLayer.player=nil }
}

struct IOSTranscript: View {
    @EnvironmentObject private var model: IOSAppModel
    @Environment(\.lingoTheme) private var theme
    @ObservedObject var coordinator: PlaybackCoordinator
    @ObservedObject var clock: PlaybackClock
    @State private var following=true
    init(coordinator: PlaybackCoordinator) { self.coordinator=coordinator;clock=coordinator.clock }
    var body: some View {
        VStack(alignment:.leading,spacing:LingoSpacing.elementGap) {
            HStack {
                Text(coordinator.subtitleStatus).font(.caption).foregroundStyle(theme.textSecondary)
                Spacer()
                if !following { Button("回到当前句") { following=true }.buttonStyle(LingoButtonStyle()) }
            }.padding(.horizontal,LingoSpacing.pageHorizontal)
            IOSSubtitlePreferences()
            if coordinator.cues.isEmpty { EmptyState(title:"暂无可用字幕",detail:"仍可使用播放控制和笔记。",symbol:"captions.bubble").padding(LingoSpacing.pageHorizontal);Spacer() }
            else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment:.leading,spacing:LingoSpacing.cardGap) {
                            ForEach(Array(coordinator.cues.enumerated()),id:\.element.id) { index,cue in
                                VStack(alignment:.leading,spacing:LingoSpacing.elementGap) {
                                    Button { coordinator.seek(Double(cue.startMs)/1000) } label: {
                                        HStack { Text(playerTime(Double(cue.startMs)/1000));Spacer();Image(systemName:"play.circle") }.font(.caption.monospacedDigit()).frame(minHeight:44).contentShape(Rectangle())
                                    }.buttonStyle(.plain).foregroundStyle(theme.brandText).accessibilityLabel("跳到字幕 \(playerTime(Double(cue.startMs)/1000))")
                                    if model.english,!cue.english.isEmpty { IOSSubtitleWords(cue:cue) }
                                    if model.chinese,!cue.chinese.isEmpty { Text(cue.chinese).font(.subheadline).foregroundStyle(theme.textSecondary) }
                                }.padding(LingoSpacing.elementGap).frame(maxWidth:.infinity,alignment:.leading)
                                    .background(clock.cueIndex == index ? theme.brandSoft : theme.surface,in:RoundedRectangle(cornerRadius:LingoRadius.card))
                                    .contentShape(RoundedRectangle(cornerRadius:LingoRadius.card))
                                    .onTapGesture { coordinator.seek(Double(cue.startMs)/1000) }.id(cue.id)
                            }
                        }.padding(LingoSpacing.pageHorizontal)
                    }.simultaneousGesture(DragGesture(minimumDistance:4).onChanged { _ in following=false })
                        .onReceive(clock.$cueIndex.removeDuplicates()) { index in
                            if following,model.autoFollow,let index,coordinator.cues.indices.contains(index) { proxy.scrollTo(coordinator.cues[index].id,anchor:.center) }
                        }
                        .onChange(of:following) { _,value in if value,let index=clock.cueIndex,coordinator.cues.indices.contains(index) { proxy.scrollTo(coordinator.cues[index].id,anchor:.center) } }
                }
            }
        }
    }
}
struct IOSSubtitlePreferences: View {
    @EnvironmentObject private var model: IOSAppModel
    @Environment(\.lingoTheme) private var theme
    var body: some View {
        HStack {
            language("英文",selected:model.english) { model.english.toggle() }
            language("中文",selected:model.chinese) { model.chinese.toggle() }
            Spacer()
        }.padding(.horizontal,LingoSpacing.pageHorizontal)
    }
    private func language(_ title: String,selected: Bool,action: @escaping () -> Void) -> some View {
        Button(action:action) {
            Label(title,systemImage:selected ? "checkmark.circle.fill" : "circle").font(.subheadline)
                .padding(.horizontal,LingoSpacing.cardGap).frame(minHeight:44)
                .foregroundStyle(selected ? theme.brandText : theme.textSecondary)
                .background(selected ? theme.brandSoft : theme.surface,in:Capsule()).contentShape(Capsule())
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }
}
private struct WordBoundsKey: PreferenceKey {
    static var defaultValue: [Int:Anchor<CGRect>]=[:]
    static func reduce(value: inout [Int:Anchor<CGRect>],nextValue: () -> [Int:Anchor<CGRect>]) { value.merge(nextValue(),uniquingKeysWith:{ _,new in new }) }
}
enum IOSWordHitTarget {
    static func closest(to point: CGPoint,frames: [Int:CGRect]) -> Int? {
        frames.min { lhs,rhs in
            func distance(_ rect: CGRect) -> CGFloat {
                let dx=max(rect.minX-point.x,0,point.x-rect.maxX),dy=max(rect.minY-point.y,0,point.y-rect.maxY)
                return dx*dx+dy*dy
            }
            let a=distance(lhs.value),b=distance(rhs.value)
            return a == b ? lhs.key<rhs.key : a<b
        }?.key
    }
}
struct IOSSubtitleWords: View {
    @EnvironmentObject private var model: IOSAppModel
    @Environment(\.lingoTheme) private var theme
    let cue: BilingualCue
    var body: some View {
        WordFlow(spacing:0) {
            ForEach(SubtitleTokenizer.tokens(cue.english)) { token in
                if token.isWord {
                    Text(token.text).font(.subheadline).foregroundStyle(theme.textPrimary)
                        .background(selected(token) ? theme.brandSoft : theme.transparent)
                        .anchorPreference(key:WordBoundsKey.self,value:.bounds) { [token.id:$0] }
                        .accessibilityLabel("查词 \(token.text)").accessibilityAddTraits(.isButton)
                        .accessibilityAction { select(token.id) }
                } else { Text(token.text).font(.subheadline).foregroundStyle(theme.textPrimary) }
            }
        }.overlayPreferenceValue(WordBoundsKey.self) { anchors in
            GeometryReader { geometry in
                // One full-width sentence target with compact text rows. Resolve the tap against
                // visual word bounds rather than overlapping per-word overlays.
                theme.transparent.contentShape(Rectangle()).onTapGesture { point in
                    if let offset=IOSWordHitTarget.closest(to:point,frames:anchors.mapValues { geometry[$0] }) { select(offset) }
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
    func sizeThatFits(proposal: ProposedViewSize,subviews: Subviews,cache: inout ()) -> CGSize { arrange(width:proposal.width ?? 320,subviews:subviews).size }
    func placeSubviews(in bounds: CGRect,proposal: ProposedViewSize,subviews: Subviews,cache: inout ()) {
        let result=arrange(width:bounds.width,subviews:subviews)
        for (index,point) in result.points.enumerated() { subviews[index].place(at:CGPoint(x:bounds.minX+point.x,y:bounds.minY+point.y),proposal:ProposedViewSize(width:min(bounds.width,subviews[index].sizeThatFits(.unspecified).width),height:nil)) }
    }
    private func arrange(width: CGFloat,subviews: Subviews) -> (size:CGSize,points:[CGPoint]) {
        var x: CGFloat=0,y: CGFloat=0,row: CGFloat=0,points: [CGPoint]=[]
        for view in subviews {
            let natural=view.sizeThatFits(.unspecified)
            let size=view.sizeThatFits(ProposedViewSize(width:min(width,natural.width),height:nil))
            if x>0,x+size.width>width { x=0;y+=row+rowSpacing;row=0 }
            points.append(CGPoint(x:x,y:y));x+=size.width+spacing;row=max(row,size.height)
        }
        return (CGSize(width:width,height:y+row),points)
    }
}

/// Presentation only: the shared coordinator remains the sole playback authority.
@MainActor final class IOSVideoControlsState: ObservableObject {
    @Published private(set) var visible=true
    private(set) var deadline: TimeInterval?
    private var isPlaying=false,held=false,lookupOpen=false
    private var timer: Task<Void,Never>?
    private let now: () -> TimeInterval
    init(now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) { self.now=now }
    func playing(_ value: Bool) { guard value != isPlaying else { return };isPlaying=value;interact() }
    func holding(_ value: Bool) { held=value;interact() }
    func lookup(_ value: Bool) { guard value != lookupOpen else { return };lookupOpen=value;interact() }
    func toggle() {
        if !isPlaying || lookupOpen || held { interact();return }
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
