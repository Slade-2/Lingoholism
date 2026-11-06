import SwiftUI
import AVKit
import LingoCore

struct PlayerPage: View {
    @EnvironmentObject var model: AppModel
    let audio: Bool
    @State private var tab="字幕"
    @State private var splitDrag: PlayerSplitDrag?
    @State private var draggedFraction: Double?
    var body: some View {
        Group {
            if let item=model.selectedMedia {
                GeometryReader { geometry in
                    let width=max(1,geometry.size.width-8)
                    let fraction=draggedFraction ?? model.transcriptFraction
                    HStack(spacing:0) {
                        VStack(spacing:0) {
                            VStack(alignment:.leading,spacing:LingoSpacing.s3) {
                                HStack(spacing:LingoSpacing.s2) {
                                    Button { model.returnFromPlayer() } label: {
                                        Image(systemName:"chevron.backward").frame(width:28,height:28).contentShape(Rectangle())
                                    }.buttonStyle(.plain).help("返回").accessibilityLabel("返回")
                                    Text(item.title).font(LingoTypography.sectionTitle).lineLimit(2)
                                }
                                if audio {
                                    ScrollView {
                                        VStack(spacing:LingoSpacing.s6) {
                                            ContentArtwork(item:item).frame(width:LingoLayout.podcastArtworkSize,height:LingoLayout.podcastArtworkSize)
                                            Text(item.title).font(LingoTypography.pageTitle).multilineTextAlignment(.center)
                                            SubtitleOverlay(coordinator:model.playback)
                                        }.frame(maxWidth:.infinity).padding(.vertical,LingoSpacing.s6)
                                    }
                                } else {
                                    ZStack(alignment:.bottom) {
                                        NativePlayerSurface(player:model.playback.player)
                                        SubtitleOverlay(coordinator:model.playback).padding(LingoSpacing.s3)
                                    }.frame(maxWidth:.infinity,maxHeight:.infinity)
                                        .background(LingoColors.textPrimary).clipShape(RoundedRectangle(cornerRadius:LingoRadius.card))
                                }
                            }.padding(LingoSpacing.s4).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.top)
                            Divider().overlay(LingoColors.border)
                            PlaybackControls(coordinator:model.playback).padding(.horizontal,LingoSpacing.s3).padding(.vertical,LingoSpacing.s2)
                                .background(LingoColors.surface)
                        }.frame(width:width*(1-fraction),height:geometry.size.height)
                        Rectangle().fill(LingoColors.border).frame(width:1).frame(width:8)
                            .contentShape(Rectangle()).onHover { inside in if inside { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() } }
                            .gesture(DragGesture(minimumDistance:0,coordinateSpace:.named("player-split"))
                                .onChanged { value in
                                    if splitDrag == nil { splitDrag=PlayerSplitDrag(width:width,fraction:model.transcriptFraction,pointerX:value.startLocation.x) }
                                    draggedFraction=splitDrag?.fraction(at:value.location.x)
                                }.onEnded { value in
                                    let drag=splitDrag ?? PlayerSplitDrag(width:width,fraction:model.transcriptFraction,pointerX:value.startLocation.x)
                                    model.setTranscriptFraction(drag.fraction(at:value.location.x))
                                    draggedFraction=nil;splitDrag=nil
                                })
                            .accessibilityLabel("字幕栏宽度").accessibilityValue("\(Int(fraction*100))%")
                            .accessibilityAdjustableAction { direction in
                                model.setTranscriptFraction(model.transcriptFraction+(direction == .increment ? 0.025 : -0.025))
                            }
                        VStack(alignment:.leading,spacing:LingoSpacing.s3) {
                            ChipBar(values:["字幕","词汇"],selection:$tab)
                            if tab == "字幕" { TranscriptView(coordinator:model.playback) }
                            else { WordDetailPanel(lookup:model.lookup) }
                        }.padding(LingoSpacing.s3).frame(width:width*fraction,height:geometry.size.height,alignment:.top)
                    }.coordinateSpace(name:"player-split")
                }.coordinateSpace(name:"word-player")
                    .overlayPreferenceValue(WordAnchorKey.self) { anchor in WordPopoverLayer(lookup:model.lookup,anchor:anchor) }
                    .overlay(alignment:.top) { PlayerStatus(coordinator:model.playback) }
                    .background(PlayerKeyboard(coordinator:model.playback,model:model))
                    .task(id:item.id) { await model.enterPlayer(item) }
                    .onDisappear { draggedFraction=nil;splitDrag=nil;model.lookup.close(allowResume:false);model.lookup.hideHover();model.playback.cancelSentencePlayback();model.playback.pause() }
                    .onReceive(model.playback.clock.$cueIndex.removeDuplicates().dropFirst()) { _ in model.lookup.close();model.lookup.hideHover() }
                    .onReceive(model.lookup.$showDetails) { show in if show { tab="词汇";model.lookup.showDetails=false } }
            } else { StatePanel(title:"尚未选择媒体",detail:"从资料库选择一个视频或音频。",actionTitle:"打开资料库",action:{ model.route = .library }) }
        }
    }
}
struct NativePlayerSurface: NSViewRepresentable {
    let player: AVPlayer
    func makeNSView(context: Context) -> AVPlayerView { let view=AVPlayerView();view.player=player;view.controlsStyle = .none;view.videoGravity = .resizeAspect;return view }
    func updateNSView(_ view: AVPlayerView,context: Context) { if view.player !== player { view.player=player } }
}
struct PlayerStatus: View {
    @ObservedObject var coordinator: PlaybackCoordinator
    var body: some View {
        if coordinator.loading { ProgressView("正在打开媒体…").padding().background(LingoColors.surface) }
        if let error=coordinator.error { HStack { Text(error);Button("重试") { if let item=coordinator.item { NotificationCenter.default.post(name:Notification.Name("LingoRetryPlayback"),object:item.id) } } }.padding().background(LingoColors.surface) }
    }
}
struct PlaybackControls: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var coordinator: PlaybackCoordinator
    @ObservedObject private var clock: PlaybackClock
    @State private var scrubbing=false
    @State private var target=0.0
    init(coordinator: PlaybackCoordinator) { self.coordinator=coordinator;clock=coordinator.clock }
    var body: some View {
        VStack(spacing:LingoSpacing.s1) {
            HStack(spacing:LingoSpacing.s2) {
                Text(Self.time(clock.position)).monospacedDigit()
                Slider(value:Binding(get:{ scrubbing ? target : clock.position },set:{ target=$0 }),in:0...max(1,clock.duration),onEditingChanged:{ editing in scrubbing=editing;if !editing { coordinator.seek(target) } })
                    .controlSize(.mini).accessibilityLabel("播放进度")
                Text(Self.time(clock.duration)).monospacedDigit()
            }.font(LingoTypography.caption).foregroundStyle(LingoColors.textSecondary).frame(height:14)
            HStack(spacing:LingoSpacing.s1) {
                control(clock.playing ? "暂停" : "播放",clock.playing ? "pause.fill" : "play.fill") { coordinator.toggle() }
                control("上一句","backward.end") { coordinator.sentence(-1) }.disabled(!coordinator.hasSentenceNavigation)
                control("下一句","forward.end") { coordinator.sentence(1) }.disabled(!coordinator.hasSentenceNavigation)
                Menu {
                    ForEach([0.5,0.75,1,1.25,1.5],id:\.self) { rate in
                        Button(String(format:"%.3gx",rate)) { coordinator.rate=Float(rate) }
                    }
                } label: { Text(String(format:"%.3gx",coordinator.rate)).font(LingoTypography.caption).frame(width:42,height:28).contentShape(Rectangle()) }
                    .menuStyle(.borderlessButton).fixedSize().accessibilityLabel("播放速度")
                SubtitleModeButton(compact:true)
                Spacer(minLength:0)
                control("全屏","arrow.up.left.and.arrow.down.right") { (NSApp.keyWindow ?? NSApp.mainWindow)?.toggleFullScreen(nil) }
            }.frame(height:28)
        }
    }
    private func control(_ label: String,_ symbol: String,action: @escaping () -> Void) -> some View {
        Button(action:action) {
            Image(systemName:symbol).font(.system(size:14,weight:.medium))
                .frame(width:28,height:28).foregroundStyle(LingoColors.textPrimary).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(label).help(label)
    }
    static func time(_ seconds: Double) -> String { String(format:"%d:%02d",Int(max(0,seconds))/60,Int(max(0,seconds))%60) }
}
struct SubtitleOverlay: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var coordinator: PlaybackCoordinator
    @ObservedObject private var clock: PlaybackClock
    init(coordinator: PlaybackCoordinator) { self.coordinator=coordinator;clock=coordinator.clock }
    var body: some View {
        let cue=PlayerSubtitleFrame(position:clock.position,cues:coordinator.cues).cue
        let english=cue?.english ?? "",chinese=cue?.chinese ?? ""
        if (model.english && !english.isEmpty) || (model.chinese && !chinese.isEmpty) {
            VStack(spacing:LingoSpacing.s2) {
                if model.english,!english.isEmpty,let cue { SubtitleWords(cue:cue,location:"overlay",overlay:true) }
                if model.chinese,!chinese.isEmpty { Text(chinese).font(LingoTypography.subtitleCn) }
            }.multilineTextAlignment(.center).foregroundStyle(LingoColors.surface).padding(LingoSpacing.s2).background(LingoColors.textPrimary.opacity(0.8)).clipShape(RoundedRectangle(cornerRadius:LingoRadius.control))
        }
    }
}
struct TranscriptView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var coordinator: PlaybackCoordinator
    private let clock: PlaybackClock
    @State private var following=true
    @State private var instanceID=UUID().uuidString
    init(coordinator: PlaybackCoordinator) { self.coordinator=coordinator;clock=coordinator.clock }
    var body: some View {
        VStack(alignment:.leading,spacing:LingoSpacing.s2) {
            HStack { Text("逐句字幕").font(LingoTypography.sectionTitle);Spacer();if !following { Button("回到当前句") { following=true }.buttonStyle(LingoButtonStyle()) } }.frame(height:32)
            Text(coordinator.subtitleStatus).font(LingoTypography.caption).foregroundStyle(LingoColors.textSecondary)
            if coordinator.cues.isEmpty { StatePanel(title:"暂无可用字幕",detail:"其他播放控制仍可正常使用。") }
            else {
                ScrollViewReader { reader in
                    ScrollView {
                        LazyVStack(spacing:LingoSpacing.s2) {
                        ForEach(Array(coordinator.cues.enumerated()),id:\.element.id) { index,cue in
                            HStack(alignment:.top) {
                                Text(PlaybackControls.time(Double(cue.startMs)/1000)).monospacedDigit().font(LingoTypography.caption).allowsHitTesting(false)
                                VStack(alignment:.leading,spacing:LingoSpacing.s2) {
                                    if !cue.english.isEmpty { TranscriptText(cue:cue,english:true,location:"transcript-"+instanceID,selectionStarted:{ following=false }) }
                                    if !cue.chinese.isEmpty { TranscriptText(cue:cue,english:false,location:"transcript-"+instanceID,selectionStarted:{ following=false }) }
                                };Spacer(minLength:0)
                            }.padding(LingoSpacing.s4).frame(maxWidth:.infinity,alignment:.leading)
                                .background {
                                    TranscriptCueBackground(clock:clock,cues:coordinator.cues,index:index,rate:coordinator.rate).contentShape(Rectangle())
                                        .onTapGesture { coordinator.seek(Double(cue.startMs)/1000) }
                                        .accessibilityLabel("跳到字幕，"+cue.english).accessibilityAddTraits(.isButton)
                                        .accessibilityAction { coordinator.seek(Double(cue.startMs)/1000) }
                                }.id(cue.id)

                        }
                        }
                    }
                        .background(ScrollIntentObserver { following=false;model.lookup.hideHover() })
                        .onReceive(clock.$cueIndex.removeDuplicates()) { index in
                            follow(reader,index:index)
                        }
                        .onChange(of:following) { _,value in
                            if value { follow(reader,index:TranscriptSubtitleFrame(position:clock.position,cues:coordinator.cues).index,requiresAutoFollow:false) }
                        }
                        .onChange(of:model.autoFollow) { _,value in
                            guard value else { return }
                            if !following { following=true }
                            follow(reader,index:TranscriptSubtitleFrame(position:clock.position,cues:coordinator.cues).index,requiresAutoFollow:false)
                        }
                }
            }
        }.padding(LingoSpacing.s3)
    }
    private func follow(_ reader: ScrollViewProxy,index: Int?,requiresAutoFollow: Bool=true) {
        guard following,(!requiresAutoFollow || model.autoFollow),let index,coordinator.cues.indices.contains(index) else { return }
        withAnimation(.easeInOut(duration:TranscriptFollowMotion.duration)) { reader.scrollTo(coordinator.cues[index].id,anchor:.center) }
    }
}
/// Keep the 200ms clock out of the collection identity/layout graph.
/// Only the cue background needs a clock-driven redraw.
private struct TranscriptCueBackground: View {
    @ObservedObject var clock: PlaybackClock
    let cues: [BilingualCue]
    let index: Int
    let rate: Float
    var body: some View {
        let frame=TranscriptSubtitleFrame(position:clock.position,cues:cues)
        let cue=frame.index == index ? frame.cue : nil
        let fraction=cue.map { PlayerSubtitleFrame.progress(position:clock.position,cue:$0) } ?? 0
        let remaining=cue.map { max(0,Double($0.endMs)/1000-clock.position)/Double(max(rate,0.01)) } ?? 0
        TranscriptProgressFill(fraction:fraction,remaining:remaining,playing:clock.playing && !clock.buffering && !clock.seeking && cue != nil,active:cue != nil,resetRevision:clock.seekRevision)
    }
}
enum TranscriptFollowMotion {
    static let duration=0.25
    static func animate(from previous: Int?,to next: Int?,playing: Bool) -> Bool {
        guard playing,let previous,let next else { return false };return next == previous+1
    }
}
struct ScrollIntentObserver: NSViewRepresentable {
    let action: () -> Void
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> NSView {
        let view=NSView()
        context.coordinator.monitor=NSEvent.addLocalMonitorForEvents(matching:.scrollWheel) { [weak view] event in
            if let view,let window=view.window,event.window === window,view.superview?.bounds.contains(view.superview!.convert(event.locationInWindow,from:nil)) == true { action() };return event
        };return view
    }
    func updateNSView(_ nsView: NSView,context: Context) {}
    static func dismantleNSView(_ nsView: NSView,coordinator: Coordinator) { if let monitor=coordinator.monitor { NSEvent.removeMonitor(monitor) } }
    final class Coordinator { var monitor: Any? }
}
struct PlayerKeyboard: NSViewRepresentable {
    let coordinator: PlaybackCoordinator
    let model: AppModel
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> NSView {
        let view=NSView()
        context.coordinator.monitor=NSEvent.addLocalMonitorForEvents(matching:.keyDown) { [weak view] event in
            guard let window=view?.window,event.window === window,window.attachedSheet == nil else { return event }
            if window.firstResponder is NSTextView || window.firstResponder is NSTextField { return event }
            if let input=window.firstResponder as? NSTextInputClient,input.hasMarkedText() { return event }
            guard event.modifierFlags.intersection([.command,.control,.option]).isEmpty else { return event }
            if event.keyCode == 53,model.lookup.anchor != nil { model.lookup.close();return nil }
            if model.lookup.anchor != nil && [48,36].contains(event.keyCode) { return event }
            switch event.keyCode {
            case 49:coordinator.toggle()
            case 123: if event.modifierFlags.contains(.shift) { coordinator.seek(coordinator.clock.position-15) } else { coordinator.sentence(-1) }
            case 124: if event.modifierFlags.contains(.shift) { coordinator.seek(coordinator.clock.position+15) } else { coordinator.sentence(1) }
            default:
                switch event.charactersIgnoringModifiers?.lowercased() {
                case "r":coordinator.sentence(0)
                case "s":model.cycleSubtitles()
                default:return event
                }
            };return nil
        }
        context.coordinator.retry=NotificationCenter.default.addObserver(forName:Notification.Name("LingoRetryPlayback"),object:nil,queue:.main) { _ in Task { @MainActor in if let item=coordinator.item { await model.enterPlayer(item,force:true) } } }
        return view
    }
    func updateNSView(_ nsView: NSView,context: Context) {}
    static func dismantleNSView(_ nsView: NSView,coordinator: Coordinator) { if let monitor=coordinator.monitor { NSEvent.removeMonitor(monitor) };if let retry=coordinator.retry { NotificationCenter.default.removeObserver(retry) } }
    final class Coordinator { var monitor: Any?;var retry: NSObjectProtocol? }
}

struct WordDetailPanel: View {
    @ObservedObject var lookup: WordLookupModel
    var body: some View {
        if lookup.cue != nil { WordPopover(lookup:lookup,detail:true) }
        else { StatePanel(title:"尚未选择单词",detail:"点字幕中的英文单词查看词典与本句解释。") }
    }
}
