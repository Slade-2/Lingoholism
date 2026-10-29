import SwiftUI
import AVFoundation
#if os(macOS)
import AppKit
#else
import UIKit
#endif

@MainActor public final class PlaybackClock: ObservableObject {
    @Published public var position=0.0
    @Published public var duration=0.0
    @Published public var playing=false
    @Published public var buffering=false
    @Published public var cueIndex: Int?
    // Presentation observes seek boundaries without changing playback or accounting.
    @Published public fileprivate(set) var seeking=false
    @Published public fileprivate(set) var seekRevision=0
}
@MainActor public final class PlaybackCoordinator: ObservableObject {
    public let player=AVPlayer()
    public let clock=PlaybackClock()
    public private(set) var manualPlaybackRevision=0
    @Published public var item: ContentItem?
    @Published public var cues: [BilingualCue]=[]
    @Published public var chineseCues: [BilingualCue]=[]
    @Published public var loading=false
    @Published public var error: String?
    @Published public var subtitleStatus=""
    @Published public var rate: Float=1 { didSet { if clock.playing { player.rate=rate } } }
    private var store: UserStore?
    private var onSave: (() -> Void)?
    private var refreshURL: (() async throws -> URL)?
    private var retainedResource: PlaybackResource?
    public var beforePlay: (() -> Bool)?
    public var onStateChange: (() -> Void)?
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
    private var seekRevision=0 { didSet { clock.seekRevision=seekRevision } }
    private var seeking=false { didSet { clock.seeking=seeking } }
    private var refreshed=false
    private var hasPlayed=false
    public init() {
        observer=player.addPeriodicTimeObserver(forInterval:CMTime(seconds:0.2,preferredTimescale:600),queue:.main) { [weak self] _ in
            // Read when the main-actor task runs: a captured pre-seek tick can
            // otherwise arrive after seek completion and briefly restore old UI.
            Task { @MainActor in guard let self else { return };self.tick(self.player.currentTime().seconds) }
        }
        #if os(macOS)
        let lifecycle=[NSApplication.willTerminateNotification,NSApplication.didResignActiveNotification]
        #else
        let lifecycle=[UIApplication.willTerminateNotification,UIApplication.didEnterBackgroundNotification]
        #endif
        for name in lifecycle {
            notifications.append(NotificationCenter.default.addObserver(forName:name,object:nil,queue:.main) { [weak self] _ in MainActor.assumeIsolated { self?.flush() } })
        }
        notifications.append(NotificationCenter.default.addObserver(forName:.AVPlayerItemDidPlayToEndTime,object:nil,queue:.main) { [weak self] note in
            Task { @MainActor in guard let self,note.object as? AVPlayerItem === self.player.currentItem else { return };self.clock.playing=false;self.flush(completed:true) }
        })
    }
    public func load(_ item: ContentItem,store: UserStore?,rate: Float,force: Bool=false,onSave: @escaping () -> Void,resolve: () async throws -> PlaybackMedia) async {
        guard force || self.item?.id != item.id else { return }
        let resumePosition=self.item?.id == item.id ? clock.position : Double(item.positionMs)/1000
        sentenceEnd=nil;pause();flush();generation=UUID();let request=generation
        player.replaceCurrentItem(with:nil);retainedResource?.stop();retainedResource=nil;refreshURL=nil
        for url in scopes { url.stopAccessingSecurityScopedResource() };scopes=[]
        self.store=store;self.onSave=onSave;self.item=item;loading=true;error=nil;cues=[];chineseCues=[];hasPlayed=false;refreshed=false
        clock.position=resumePosition;clock.duration=Double(item.durationMs ?? 0)/1000;clock.cueIndex=nil;clock.buffering=false
        self.rate=rate
        defer { if generation == request { loading=false } }
        do {
            let media=try await resolve()
            guard request == generation else { media.resource?.stop();for url in media.scopes { url.stopAccessingSecurityScopedResource() };return }
            scopes=media.scopes;refreshURL=media.refreshURL;retainedResource=media.resource
            let en=SRTParser.parse(media.english),zh=SRTParser.parse(media.chinese)
            var failures=media.failures
            if !media.english.isEmpty && en.isEmpty { failures.append("英文字幕格式无法识别") }
            if !media.chinese.isEmpty && zh.isEmpty { failures.append("中文字幕格式无法识别") }
            cues=SubtitleTimeline.merge(english:en,chinese:zh);chineseCues=SubtitleTimeline.merge(english:[],chinese:zh)
            subtitleStatus=failures.isEmpty ? "双语字幕已加载" : failures.joined(separator:" · ")
            let playback=AVPlayerItem(asset:media.asset);playback.audioTimePitchAlgorithm = .spectral
            if item.kind == .video { await suppressEmbeddedSubtitles(on:playback) }
            guard request == generation else { return }
            statusObservation=playback.observe(\.status,options:[.new]) { [weak self] current,_ in
                Task { @MainActor in guard let self,request == self.generation else { return }
                    if current.status == .failed {
                        if self.refreshURL != nil && !self.refreshed { self.refreshed=true;await self.reconnect() }
                        else { self.error="播放失败，请检查网络或文件后重试。";self.pause() }
                    }
                }
            }
            player.replaceCurrentItem(with:playback);seek(clock.position)
        } catch { if request == generation { self.error="无法打开媒体，请检查文件、网络或 Keychain 授权后重试。" } }
    }
    private func suppressEmbeddedSubtitles(on playback: AVPlayerItem) async {
        // App captions come from SRT. Suppress native rendering before attaching
        // the item, including while selection metadata is loading/unavailable.
        let output=AVPlayerItemLegibleOutput()
        output.suppressesPlayerRendering=true;playback.add(output)
        // Explicit Off overrides automatic selection for this group only; leave
        // audio selection alone. Metadata failure still uses the status/retry path.
        if let group=try? await playback.asset.loadMediaSelectionGroup(for:.legible) {
            playback.select(nil,in:group)
        }
    }
    private func reconnect() async {
        guard let refreshURL else { return }
        let request=generation,position=clock.position,wasPlaying=clock.playing
        do {
            let url=try await refreshURL()
            guard request == generation else { return }
            let replacement=AVPlayerItem(url:url);replacement.audioTimePitchAlgorithm = .spectral
            if item?.kind == .video { await suppressEmbeddedSubtitles(on:replacement) }
            guard request == generation else { return }
            statusObservation=replacement.observe(\.status,options:[.new]) { [weak self] current,_ in
                Task { @MainActor in guard let self,request == self.generation else { return }
                    if current.status == .failed { self.error="资源重新授权后仍无法播放，请重试。";self.pause() }
                }
            }
            player.replaceCurrentItem(with:replacement);seek(position);if wasPlaying { play() }
        } catch { guard request == generation else { return };self.error="无法重新授权媒体，请检查连接后重试。";pause() }
    }
    public func play() { guard player.currentItem != nil,error == nil,beforePlay?() != false else { return };hasPlayed=true;player.playImmediately(atRate:rate);clock.playing=true;lastTick=ProcessInfo.processInfo.systemUptime;lastPosition=clock.position;onStateChange?() }
    public func pause() { tick(player.currentTime().seconds);player.pause();clock.playing=false;flush();onStateChange?() }
    public func toggle() { setPlaying(!clock.playing) }
    public func setPlaying(_ value: Bool) { manualPlaybackRevision+=1;value ? play() : pause() }
    public func stopCaching() { retainedResource?.stopCaching() }
    public func unload() { pause();generation=UUID();statusObservation=nil;player.replaceCurrentItem(with:nil);retainedResource?.stop();retainedResource=nil;item=nil;onStateChange?() }
    public func seek(_ seconds: Double) {
        sentenceEnd=nil;seekRevision+=1
        let request=generation,seekID=seekRevision
        seeking=true;lastTick=ProcessInfo.processInfo.systemUptime
        let target=max(0,clock.duration>0 ? min(seconds,clock.duration) : seconds)
        clock.position=target;clock.cueIndex=SubtitleTimeline.activeIndex(at:Int(target*1000),in:cues);lastPosition=target
        player.seek(to:CMTime(seconds:target,preferredTimescale:1000),toleranceBefore:.zero,toleranceAfter:.zero) { [weak self] _ in Task { @MainActor in guard let self,self.generation == request,self.seekRevision == seekID else { return };self.seeking=false;self.lastTick=ProcessInfo.processInfo.systemUptime } }
    }
    public func playSentence(startMs: Int,endMs: Int) async {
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
    public func cancelSentencePlayback() { sentenceEnd=nil;seekRevision+=1;seeking=false }
    private var navigationCues: [BilingualCue] { cues.isEmpty ? chineseCues : cues }
    public var hasSentenceNavigation: Bool { !navigationCues.isEmpty }
    public func sentence(_ offset: Int) {
        let timeline=navigationCues
        guard !timeline.isEmpty else { return }
        let previous=timeline.lastIndex(where:{ Double($0.startMs)/1000<=clock.position }) ?? -1
        seek(Double(timeline[min(timeline.count-1,max(0,previous+offset))].startMs)/1000)
    }
    private func tick(_ seconds: Double) {
        guard seconds.isFinite else { return }
        let now=ProcessInfo.processInfo.systemUptime,elapsed=now-lastTick
        if !seeking,player.timeControlStatus == .playing,seconds>lastPosition,elapsed>0,elapsed<1 { pendingSeconds+=elapsed }
        lastTick=now;lastPosition=seconds
        if !seeking { clock.position=seconds }
        if let duration=player.currentItem?.duration.seconds,duration.isFinite,duration>0 { clock.duration=duration }
        clock.playing=player.rate>0
        clock.buffering=player.timeControlStatus == .waitingToPlayAtSpecifiedRate
        clock.cueIndex=SubtitleTimeline.activeIndex(at:Int(clock.position*1000),in:cues)
        if let end=sentenceEnd,!seeking,seconds>=end { sentenceEnd=nil;pause();return }
        if now-lastSave>=5 { flush() };onStateChange?()
    }
    public func freezeClockForPreview() {
        pause()
        if let observer { player.removeTimeObserver(observer);self.observer=nil }
    }
    public func flush(completed: Bool=false) {
        guard let item,hasPlayed else { return }
        do { try store?.savePlayback(mediaID:item.id,positionMs:Int(clock.position*1000),durationMs:Int(clock.duration*1000),completed:completed || (clock.duration>0 && clock.position>=clock.duration-0.3),seconds:pendingSeconds)
            pendingSeconds=0;lastSave=ProcessInfo.processInfo.systemUptime;onSave?()
        } catch { lastSave=ProcessInfo.processInfo.systemUptime;self.error="播放记录未保存，请检查磁盘空间后重试。" }
    }
}

/// Platform adapters resolve files/credentials; all playback behavior remains shared.
public struct PlaybackMedia {
    public let asset: AVURLAsset
    public var english: String
    public var chinese: String
    public var failures: [String]
    public var scopes: [URL]
    public var refreshURL: (() async throws -> URL)?
    public var resource: PlaybackResource?
    public init(url: URL,english: String="",chinese: String="",failures: [String]=[],scopes: [URL]=[],refreshURL: (() async throws -> URL)?=nil,resource: PlaybackResource?=nil,asset: AVURLAsset?=nil) {
        self.asset=asset ?? AVURLAsset(url:url);self.english=english;self.chinese=chinese;self.failures=failures;self.scopes=scopes;self.refreshURL=refreshURL;self.resource=resource
    }
}

public protocol PlaybackResource: AnyObject { func stop();func stopCaching() }
