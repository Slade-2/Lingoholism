import AVFoundation
import MediaPlayer
import UIKit
import LingoCore

/// iOS system integration only. Position, manual revisions and persistence belong to LingoCore.
@MainActor final class IOSAudioPlayback {
    private let playback: PlaybackCoordinator
    private var notifications: [NSObjectProtocol]=[]
    private var targets: [(MPRemoteCommand,Any)]=[]
    private var interruption=PlaybackInterruptionSession()
    private var lastUpdate=0.0
    private var artworkID: String?
    private var artwork: MPMediaItemArtwork?
    init(playback: PlaybackCoordinator) {
        self.playback=playback
        playback.beforePlay={ [weak self] in
            do { try AVAudioSession.sharedInstance().setCategory(.playback,mode:.default,options:[]);try AVAudioSession.sharedInstance().setActive(true);return true }
            catch { self?.playback.error="音频会话无法激活，请重试。";return false }
        }
        playback.onStateChange={ [weak self] in self?.update() }
        let center=MPRemoteCommandCenter.shared()
        bind(center.playCommand) { [weak self] in self?.playback.setPlaying(true) }
        bind(center.pauseCommand) { [weak self] in self?.playback.setPlaying(false) }
        bind(center.togglePlayPauseCommand) { [weak self] in self?.playback.toggle() }
        center.skipForwardCommand.preferredIntervals=[15];center.skipBackwardCommand.preferredIntervals=[15]
        bind(center.skipForwardCommand) { [weak self] in guard let self else { return };self.playback.seek(self.playback.clock.position+15) }
        bind(center.skipBackwardCommand) { [weak self] in guard let self else { return };self.playback.seek(self.playback.clock.position-15) }
        notifications.append(NotificationCenter.default.addObserver(forName:AVAudioSession.interruptionNotification,object:nil,queue:.main) { [weak self] note in
            MainActor.assumeIsolated { self?.interrupted(note) }
        })
        notifications.append(NotificationCenter.default.addObserver(forName:AVAudioSession.routeChangeNotification,object:nil,queue:.main) { [weak self] note in
            MainActor.assumeIsolated {
                guard let self,let raw=note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,AVAudioSession.RouteChangeReason(rawValue:raw) == .oldDeviceUnavailable else { return }
                self.playback.setPlaying(false);self.update(force:true)
            }
        })
        notifications.append(NotificationCenter.default.addObserver(forName:AVAudioSession.mediaServicesWereResetNotification,object:nil,queue:.main) { [weak self] _ in
            MainActor.assumeIsolated { self?.playback.setPlaying(false);self?.playback.error="系统音频服务已重置，请点重试重新打开。" }
        })
        update(force:true)
    }
    private func bind(_ command: MPRemoteCommand,action: @escaping @MainActor () -> Void) {
        let target=command.addTarget { [weak self] _ in
            // MediaPlayer dispatches command handlers on an arbitrary queue.
            Task { @MainActor in guard self?.playback.item?.kind == .audio else { return };action();self?.update(force:true) }
            return .success
        };targets.append((command,target))
    }
    private func interrupted(_ note: Notification) {
        guard let raw=note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,let type=AVAudioSession.InterruptionType(rawValue:raw) else { return }
        if type == .began {
            let wasPlaying=playback.clock.playing
            playback.setPlaying(false)
            interruption.begin(mediaID:playback.item?.id,playing:wasPlaying,revision:playback.manualPlaybackRevision)
        } else {
            let raw=note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            if interruption.end(mediaID:playback.item?.id,revision:playback.manualPlaybackRevision,shouldResume:AVAudioSession.InterruptionOptions(rawValue:raw).contains(.shouldResume)) { playback.play() }
        }
        update(force:true)
    }
    func update(force: Bool=false) {
        let now=ProcessInfo.processInfo.systemUptime
        guard force || now-lastUpdate>=1 else { return };lastUpdate=now
        let enabled=playback.item?.kind == .audio
        for (command,_) in targets { command.isEnabled=enabled }
        guard enabled,let item=playback.item else { MPNowPlayingInfoCenter.default().nowPlayingInfo=nil;return }
        if artworkID != item.id {
            artworkID=item.id;artwork=nil
            if let path=item.coverPath,let image=UIImage(contentsOfFile:path) { artwork=MPMediaItemArtwork(boundsSize:image.size,requestHandler:{ _ in image }) }
        }
        var info: [String:Any]=[MPMediaItemPropertyTitle:item.title,MPMediaItemPropertyPlaybackDuration:playback.clock.duration,MPNowPlayingInfoPropertyElapsedPlaybackTime:playback.clock.position,MPNowPlayingInfoPropertyPlaybackRate:playback.clock.playing ? playback.rate : 0,MPNowPlayingInfoPropertyDefaultPlaybackRate:playback.rate,MPNowPlayingInfoPropertyMediaType:MPNowPlayingInfoMediaType.audio.rawValue]
        if let artwork { info[MPMediaItemPropertyArtwork]=artwork }
        MPNowPlayingInfoCenter.default().nowPlayingInfo=info
    }
}
