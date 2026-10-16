import SwiftUI
import AVKit
import LingoCore

struct PlayerPage: View {
    @EnvironmentObject var model: AppModel
    let audio: Bool
    @State private var cinema=false
    @State private var tab="字幕"
    var body: some View {
        Group {
            if let item=model.selectedMedia {
                HStack(alignment:.top,spacing:0) {
                    if audio {
                        ScrollView { VStack(spacing:LingoSpacing.s6) {
                            ContentArtwork(item:item).frame(width:LingoLayout.podcastArtworkSize,height:LingoLayout.podcastArtworkSize)
                            Text(item.title).font(LingoTypography.pageTitle).lineLimit(2)
                            PlaybackControls(coordinator:model.playback)
                            SubtitleOverlay(coordinator:model.playback)
                            NotesPanel(coordinator:model.playback)
                        }.padding(LingoSpacing.s6) }.frame(maxWidth:.infinity)
                        TranscriptView(coordinator:model.playback).frame(maxWidth:.infinity)
                    } else {
                        VStack(alignment:.leading,spacing:LingoSpacing.s3) {
                            HStack { Text(item.title).font(LingoTypography.sectionTitle).lineLimit(1);Spacer();Button(cinema ? "学习模式" : "影院模式") { cinema.toggle() }.buttonStyle(LingoButtonStyle()) }
                            ZStack(alignment:.bottom) {
                                NativePlayerSurface(player:model.playback.player).frame(minHeight:140,maxHeight:.infinity)
                                SubtitleOverlay(coordinator:model.playback).padding(LingoSpacing.s3).allowsHitTesting(false)
                            }.background(LingoColors.textPrimary).clipShape(RoundedRectangle(cornerRadius:LingoRadius.card))
                            PlaybackControls(coordinator:model.playback)
                            TranscriptView(coordinator:model.playback).frame(minHeight:120,maxHeight:220)
                        }.padding(LingoSpacing.s6)
                        if !cinema {
                            Rectangle().fill(LingoColors.border).frame(width:1)
                            VStack(alignment:.leading,spacing:LingoSpacing.s4) {
                                ChipBar(values:["字幕","笔记","词汇"],selection:$tab)
                                if tab == "字幕" { SubtitlePreferences();TranscriptView(coordinator:model.playback) }
                                else if tab == "笔记" { NotesPanel(coordinator:model.playback) }
                                else { StatePanel(title:"词汇",detail:"点词查词将在查词里程碑接入。") }
                            }.padding(LingoSpacing.s4).frame(width:LingoLayout.inspectorWidth).frame(maxHeight:.infinity,alignment:.top)
                        }
                    }
                }.overlay(alignment:.top) { PlayerStatus(coordinator:model.playback) }
                    .background(PlayerKeyboard(coordinator:model.playback,model:model))
                    .task(id:item.id) { await model.playback.load(item,model:model) }
                    .onDisappear { model.playback.pause() }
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
        VStack(spacing:LingoSpacing.s2) {
            HStack { Text(Self.time(clock.position)).monospacedDigit();Slider(value:Binding(get:{ scrubbing ? target : clock.position },set:{ target=$0 }),in:0...max(1,clock.duration),onEditingChanged:{ editing in scrubbing=editing;if !editing { coordinator.seek(target) } }).accessibilityLabel("播放进度");Text(Self.time(clock.duration)).monospacedDigit() }
            HStack(spacing:LingoSpacing.s2) {
                control("上一句","backward.end") { coordinator.sentence(-1) }
                control("后退15秒","gobackward.15") { coordinator.seek(clock.position-15) }
                control(clock.playing ? "暂停" : "播放",clock.playing ? "pause.fill" : "play.fill") { coordinator.toggle() }
                control("前进15秒","goforward.15") { coordinator.seek(clock.position+15) }
                control("下一句","forward.end") { coordinator.sentence(1) }
                Picker("速度",selection:$coordinator.rate) { ForEach([0.5,0.75,1,1.25,1.5],id:\.self) { Text(String(format:"%.2fx",$0)).tag(Float($0)) } }.labelsHidden().frame(width:85).accessibilityLabel("播放速度")
                Slider(value:Binding(get:{ Double(coordinator.player.volume) },set:{ coordinator.player.volume=Float($0) }),in:0...1).frame(maxWidth:70).accessibilityLabel("音量")
                Menu { SubtitlePreferences() } label: { Image(systemName:"captions.bubble") }.accessibilityLabel("字幕开关")
                control("全屏","arrow.up.left.and.arrow.down.right") { (NSApp.keyWindow ?? NSApp.mainWindow)?.toggleFullScreen(nil) }
            }
        }.font(LingoTypography.supporting)
    }
    private func control(_ label: String,_ symbol: String,action: @escaping () -> Void) -> some View { Button(action:action) { Image(systemName:symbol).frame(minWidth:24,minHeight:28).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel(label).help(label) }
    static func time(_ seconds: Double) -> String { String(format:"%d:%02d",Int(max(0,seconds))/60,Int(max(0,seconds))%60) }
}
struct SubtitlePreferences: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        Toggle("英文字幕",isOn:$model.english).onChange(of:model.english) { _,v in model.savePreference("subtitle.en",String(v)) }
        Toggle("中文字幕",isOn:$model.chinese).onChange(of:model.chinese) { _,v in model.savePreference("subtitle.zh",String(v)) }
    }
}
struct SubtitleOverlay: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var coordinator: PlaybackCoordinator
    @ObservedObject private var clock: PlaybackClock
    init(coordinator: PlaybackCoordinator) { self.coordinator=coordinator;clock=coordinator.clock }
    var body: some View {
        let english=clock.cueIndex.flatMap { coordinator.cues.indices.contains($0) ? coordinator.cues[$0].english : nil } ?? ""
        let chinese=SubtitleTimeline.activeIndex(at:Int(clock.position*1000),in:coordinator.chineseCues).map { coordinator.chineseCues[$0].chinese } ?? ""
        if (model.english && !english.isEmpty) || (model.chinese && !chinese.isEmpty) {
            VStack(spacing:LingoSpacing.s2) {
                if model.english,!english.isEmpty { Text(english).font(LingoTypography.subtitleEn) }
                if model.chinese,!chinese.isEmpty { Text(chinese).font(LingoTypography.subtitleCn) }
            }.multilineTextAlignment(.center).foregroundStyle(LingoColors.surface).padding(LingoSpacing.s2).background(LingoColors.textPrimary.opacity(0.8)).clipShape(RoundedRectangle(cornerRadius:LingoRadius.control))
        }
    }
}
struct TranscriptView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var coordinator: PlaybackCoordinator
    @ObservedObject private var clock: PlaybackClock
    @State private var following=true
    init(coordinator: PlaybackCoordinator) { self.coordinator=coordinator;clock=coordinator.clock }
    var body: some View {
        VStack(alignment:.leading,spacing:LingoSpacing.s2) {
            HStack { Text("逐句字幕").font(LingoTypography.sectionTitle);Spacer();if !following { Button("回到当前句") { following=true }.buttonStyle(LingoButtonStyle()) } }
            Text(coordinator.subtitleStatus).font(LingoTypography.caption).foregroundStyle(LingoColors.textSecondary)
            if coordinator.cues.isEmpty { StatePanel(title:"暂无可用字幕",detail:"其他播放控制仍可正常使用。") }
            else {
                ScrollViewReader { reader in
                    ScrollView { LazyVStack(alignment:.leading,spacing:LingoSpacing.s2) {
                        ForEach(Array(coordinator.cues.enumerated()),id:\.element.id) { index,cue in
                            Button { coordinator.seek(Double(cue.startMs)/1000) } label: {
                                HStack(alignment:.top) { Text(PlaybackControls.time(Double(cue.startMs)/1000)).monospacedDigit().font(LingoTypography.caption);VStack(alignment:.leading,spacing:LingoSpacing.s1) { if !cue.english.isEmpty { Text(cue.english) };if !cue.chinese.isEmpty { Text(cue.chinese).font(LingoTypography.supporting).foregroundStyle(LingoColors.textSecondary) } };Spacer(minLength:0) }.padding(LingoSpacing.s3).frame(maxWidth:.infinity,alignment:.leading).background(clock.cueIndex == index ? LingoColors.brandSoft : LingoColors.surfaceSubtle).clipShape(RoundedRectangle(cornerRadius:LingoRadius.control)).contentShape(Rectangle())
                            }.buttonStyle(.plain).id(cue.id)
                        }
                    } }.simultaneousGesture(DragGesture(minimumDistance:2).onChanged { _ in following=false })
                        .background(ScrollIntentObserver { following=false })
                        .onChange(of:clock.cueIndex) { _,index in if following && model.autoFollow,let index { reader.scrollTo(coordinator.cues[index].id,anchor:.center) } }
                        .onChange(of:following) { _,value in if value,let index=clock.cueIndex { reader.scrollTo(coordinator.cues[index].id,anchor:.center) } }
                }
            }
        }.padding(LingoSpacing.s3)
    }
}
struct NotesPanel: View {
    @ObservedObject var coordinator: PlaybackCoordinator
    @State private var draft=""
    @State private var editing: UserStore.Note?
    var body: some View {
        VStack(alignment:.leading,spacing:LingoSpacing.s3) {
            TextField("写下当前时间点的笔记",text:$draft).textFieldStyle(.roundedBorder)
            HStack { Button(editing == nil ? "添加笔记" : "保存修改") { coordinator.saveNote(draft,id:editing?.id,timeMs:editing?.timeMs);draft="";editing=nil }.buttonStyle(LingoButtonStyle(primary:true));if editing != nil { Button("取消") { draft="";editing=nil } } }
            ScrollView { LazyVStack(alignment:.leading) { ForEach(coordinator.notes) { note in
                VStack(alignment:.leading) { Button(PlaybackControls.time(Double(note.timeMs)/1000)) { coordinator.seek(Double(note.timeMs)/1000) };Text(note.text).textSelection(.enabled);HStack { Button("编辑") { editing=note;draft=note.text };Button("删除",role:.destructive) { coordinator.deleteNote(note) } } }.padding(LingoSpacing.s2)
            } } }
            if coordinator.notes.isEmpty { Text("暂无笔记").foregroundStyle(LingoColors.textSecondary) }
        }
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
            switch event.keyCode {
            case 49:coordinator.toggle()
            case 123: if event.modifierFlags.contains(.shift) { coordinator.seek(coordinator.clock.position-15) } else { coordinator.sentence(-1) }
            case 124: if event.modifierFlags.contains(.shift) { coordinator.seek(coordinator.clock.position+15) } else { coordinator.sentence(1) }
            default:
                switch event.charactersIgnoringModifiers?.lowercased() {
                case "r":coordinator.sentence(0)
                case "e":model.english.toggle();model.savePreference("subtitle.en",String(model.english))
                case "c":model.chinese.toggle();model.savePreference("subtitle.zh",String(model.chinese))
                default:return event
                }
            };return nil
        }
        context.coordinator.retry=NotificationCenter.default.addObserver(forName:Notification.Name("LingoRetryPlayback"),object:nil,queue:.main) { _ in Task { @MainActor in if let item=coordinator.item { await coordinator.load(item,model:model,force:true) } } }
        return view
    }
    func updateNSView(_ nsView: NSView,context: Context) {}
    static func dismantleNSView(_ nsView: NSView,coordinator: Coordinator) { if let monitor=coordinator.monitor { NSEvent.removeMonitor(monitor) };if let retry=coordinator.retry { NotificationCenter.default.removeObserver(retry) } }
    final class Coordinator { var monitor: Any?;var retry: NSObjectProtocol? }
}
