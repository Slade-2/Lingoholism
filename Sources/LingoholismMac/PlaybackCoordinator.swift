import SwiftUI
import AVKit
import LingoCore

@MainActor final class PlaybackClock: ObservableObject {
    @Published var position=0.0
    @Published var duration=0.0
    @Published var playing=false
    @Published var cueIndex: Int?
}
@MainActor final class PlaybackCoordinator: ObservableObject {
    let player=AVPlayer()
    let clock=PlaybackClock()
    private(set) var manualPlaybackRevision=0
    @Published var item: ContentItem?
    @Published var cues: [BilingualCue]=[]
    @Published var chineseCues: [BilingualCue]=[]
    @Published var loading=false
    @Published var error: String?
    @Published var subtitleStatus=""
    @Published var notes: [UserStore.Note]=[]
    @Published var rate: Float=1 { didSet { if clock.playing { player.rate=rate } } }
    private weak var model: AppModel?
    private var observer: Any?
    private var statusObservation: NSKeyValueObservation?
    private var notifications: [NSObjectProtocol]=[]
    private var scopes: [URL]=[]
    private var generation=UUID()
    private var pendingSeconds=0.0
    private var lastTick=ProcessInfo.processInfo.systemUptime
    private var lastPosition=0.0
    private var lastSave=ProcessInfo.processInfo.systemUptime
    private var sentenceEnd: Double?
    private var seekRevision=0
    private var seeking=false
    private var refreshed=false
    private var hasPlayed=false
    init() {
        observer=player.addPeriodicTimeObserver(forInterval:CMTime(seconds:0.2,preferredTimescale:600),queue:.main) { [weak self] time in
            Task { @MainActor in self?.tick(time.seconds) }
        }
        for name in [NSApplication.willTerminateNotification,NSApplication.didResignActiveNotification] {
            notifications.append(NotificationCenter.default.addObserver(forName:name,object:nil,queue:.main) { [weak self] _ in MainActor.assumeIsolated { self?.flush() } })
        }
        notifications.append(NotificationCenter.default.addObserver(forName:.AVPlayerItemDidPlayToEndTime,object:nil,queue:.main) { [weak self] note in
            Task { @MainActor in guard let self,note.object as? AVPlayerItem === self.player.currentItem else { return };self.clock.playing=false;self.flush(completed:true) }
        })
    }
    func load(_ item: ContentItem,model: AppModel,force: Bool=false) async {
        guard force || self.item?.id != item.id else { return }
        let resumePosition=self.item?.id == item.id ? clock.position : Double(item.positionMs)/1000
        model.lookup.close(allowResume:false);model.lookup.hideHover()
        sentenceEnd=nil;pause();flush();generation=UUID();let request=generation
        for url in scopes { url.stopAccessingSecurityScopedResource() };scopes=[]
        self.model=model;self.item=item;loading=true;error=nil;cues=[];chineseCues=[];notes=[];hasPlayed=false;refreshed=false
        clock.position=resumePosition;clock.duration=Double(item.durationMs ?? 0)/1000;clock.cueIndex=nil
        player.replaceCurrentItem(with:nil);rate=Float(model.speed)
        defer { if generation == request { loading=false } }
        do {
            let url: URL
            var english="",chinese="",failures: [String]=[]
            if item.source == .local {
                guard let data=item.bookmark else { throw LingoError.message("文件缺失，请在资料库重新定位。") }
                url=try LocalContentImporter.resolve(data)
                if url.startAccessingSecurityScopedResource() { scopes.append(url) }
                var folder=url.deletingLastPathComponent()
                if let data=item.folderBookmark { folder=try LocalContentImporter.resolve(data);if folder.startAccessingSecurityScopedResource() { scopes.append(folder) } }
                guard FileManager.default.isReadableFile(atPath:url.path) else { throw LingoError.message("原文件无法读取，请在资料库重新定位。") }
                for (key,label) in [(item.englishKey,"英文"),(item.chineseKey,"中文")] {
                    guard let key else { failures.append("缺\(label)字幕");continue }
                    do { let text=try String(contentsOf:folder.appendingPathComponent(key),encoding:.utf8);if label == "英文" { english=text } else { chinese=text } }
                    catch { failures.append("\(label)字幕无法读取") }
                }
            } else {
                let config=model.configuration,secrets=try await KeychainReader.load()
                url=try R2Signer.signedGET(configuration:config,secrets:secrets,key:item.mediaKey)
                let connection=R2Connection(configuration:config,secrets:secrets)
                guard let cache=model.contentCache,let index=model.remoteIndex,let raw=index.items.first(where:{ model.remoteMediaID($0.id) == item.id }) else { throw LingoError.message("索引不可用，请刷新资料库。") }
                for (key,label) in [(item.englishKey,"英文"),(item.chineseKey,"中文")] {
                    guard let key else { failures.append("缺\(label)字幕");continue }
                    do { let path=try await connection.cachedResource(cache:cache,id:raw.id,key:key,updatedAt:index.updatedAt);let text=try String(contentsOf:path,encoding:.utf8);if label == "英文" { english=text } else { chinese=text } }
                    catch { failures.append("\(label)字幕加载失败，可重试") }
                }
            }
            guard request == generation else { return }
            let en=SRTParser.parse(english),zh=SRTParser.parse(chinese)
            if !english.isEmpty && en.isEmpty { failures.append("英文字幕格式无法识别") };if !chinese.isEmpty && zh.isEmpty { failures.append("中文字幕格式无法识别") }
            cues=SubtitleTimeline.merge(english:en,chinese:zh);chineseCues=SubtitleTimeline.merge(english:[],chinese:zh);subtitleStatus=failures.isEmpty ? "双语字幕已加载" : failures.joined(separator:" · ")
            let playback=AVPlayerItem(url:url);playback.audioTimePitchAlgorithm = .spectral
            let isRemote=item.source == .r2
            statusObservation=playback.observe(\.status,options:[.new]) { [weak self] current,_ in
                Task { @MainActor in guard let self,request == self.generation else { return }
                    if current.status == .failed {
                        if isRemote && !self.refreshed { self.refreshed=true;await self.reconnect() }
                        else { self.error="播放失败，请检查网络或文件后重试。";self.pause() }
                    }
                }
            }
            player.replaceCurrentItem(with:playback)
            seek(clock.position);reloadNotes()
        } catch { if request == generation { self.error="无法打开媒体，请检查文件、网络或 Keychain 授权后重试。" } }
    }
    private func reconnect() async {
        guard let model,let item else { return }
        let request=generation
        let position=clock.position,wasPlaying=clock.playing
        do { let secrets=try await KeychainReader.load();let url=try R2Signer.signedGET(configuration:model.configuration,secrets:secrets,key:item.mediaKey)
            guard request == generation else { return }
            let replacement=AVPlayerItem(url:url);replacement.audioTimePitchAlgorithm = .spectral
            statusObservation=replacement.observe(\.status,options:[.new]) { [weak self] current,_ in Task { @MainActor in if current.status == .failed { self?.error="资源重新授权后仍无法播放，请重试。";self?.pause() } } }
            player.replaceCurrentItem(with:replacement);seek(position);if wasPlaying { play() }
        } catch { self.error="无法重新授权媒体，请检查连接后重试。";pause() }
    }
    func play() { guard player.currentItem != nil,error == nil else { return };hasPlayed=true;player.playImmediately(atRate:rate);clock.playing=true;lastTick=ProcessInfo.processInfo.systemUptime;lastPosition=clock.position }
    func pause() { tick(player.currentTime().seconds);player.pause();clock.playing=false;flush() }
    func toggle() { manualPlaybackRevision+=1;clock.playing ? pause() : play() }
    func seek(_ seconds: Double) {
        sentenceEnd=nil;seekRevision+=1
        let request=generation,seekID=seekRevision
        seeking=true;lastTick=ProcessInfo.processInfo.systemUptime
        let target=max(0,clock.duration>0 ? min(seconds,clock.duration) : seconds)
        clock.position=target;lastPosition=target
        player.seek(to:CMTime(seconds:target,preferredTimescale:1000),toleranceBefore:.zero,toleranceAfter:.zero) { [weak self] _ in Task { @MainActor in guard let self,self.generation == request,self.seekRevision == seekID else { return };self.seeking=false;self.lastTick=ProcessInfo.processInfo.systemUptime } }
    }
    func playSentence(startMs: Int,endMs: Int) async {
        guard endMs>startMs,startMs>=0,player.currentItem != nil,error == nil else { return }
        pause();sentenceEnd=nil;seekRevision+=1
        let request=generation,seekID=seekRevision,manual=manualPlaybackRevision
        seeking=true
        let start=Double(startMs)/1000
        let success=await player.seek(to:CMTime(seconds:start,preferredTimescale:1000),toleranceBefore:.zero,toleranceAfter:.zero)
        guard request == generation,seekID == seekRevision else { return }
        seeking=false
        guard manual == manualPlaybackRevision else { return }
        guard success else { error="无法定位原句，请重试。";return }
        clock.position=start;lastPosition=start;sentenceEnd=Double(endMs)/1000
        play()
    }
    func cancelSentencePlayback() { sentenceEnd=nil;seekRevision+=1;seeking=false }
    func sentence(_ offset: Int) {
        guard !cues.isEmpty else { return }
        let previous=cues.lastIndex(where:{ Double($0.startMs)/1000<=clock.position }) ?? 0
        seek(Double(cues[min(cues.count-1,max(0,previous+offset))].startMs)/1000)
    }
    private func tick(_ seconds: Double) {
        guard seconds.isFinite else { return }
        let now=ProcessInfo.processInfo.systemUptime,elapsed=now-lastTick
        if !seeking,player.timeControlStatus == .playing,seconds>lastPosition,elapsed>0,elapsed<1 { pendingSeconds+=elapsed }
        lastTick=now;lastPosition=seconds
        if !seeking { clock.position=seconds }
        if let duration=player.currentItem?.duration.seconds,duration.isFinite,duration>0 { clock.duration=duration }
        clock.playing=player.rate>0
        clock.cueIndex=SubtitleTimeline.activeIndex(at:Int(clock.position*1000),in:cues)
        if let end=sentenceEnd,!seeking,seconds>=end { sentenceEnd=nil;pause();return }
        if now-lastSave>=5 { flush() }
    }
    #if LINGO_VISUAL_QA
    func freezeClockForPreview() {
        pause()
        if let observer { player.removeTimeObserver(observer);self.observer=nil }
    }
    #endif
    func flush(completed: Bool=false) {
        guard let model,let item,hasPlayed else { return }
        do { try model.store?.savePlayback(mediaID:item.id,positionMs:Int(clock.position*1000),durationMs:Int(clock.duration*1000),completed:completed || (clock.duration>0 && clock.position>=clock.duration-0.3),seconds:pendingSeconds)
            pendingSeconds=0;lastSave=ProcessInfo.processInfo.systemUptime;try model.rebuildContent()
        } catch { lastSave=ProcessInfo.processInfo.systemUptime;self.error="播放记录未保存，请检查磁盘空间后重试。" }
    }
    func reloadNotes() { do { notes=try model?.store?.notes(mediaID:item?.id ?? "") ?? [] } catch { self.error="笔记读取失败，请重试。" } }
    func saveNote(_ text: String,id: String?=nil,timeMs: Int?=nil) {
        guard let item,!text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else { return }
        do { try model?.store?.saveNote(id:id ?? UUID().uuidString,mediaID:item.id,timeMs:timeMs ?? Int(clock.position*1000),text:text);reloadNotes() } catch { self.error="笔记保存失败，请重试。" }
    }
    func deleteNote(_ note: UserStore.Note) { do { try model?.store?.deleteNote(id:note.id);reloadNotes() } catch { self.error="笔记删除失败，请重试。" } }
}
