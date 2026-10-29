import XCTest
import AVFoundation
import Combine
@testable import LingoCore

@MainActor final class PlaybackControlTests: XCTestCase {
    private func audio() async throws -> PlaybackCoordinator {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        addTeardownBlock { try? FileManager.default.removeItem(at:root) }
        let url=root.appendingPathComponent("audio.wav");try IOSFoundationTests().wave(url)
        var body=try Data(contentsOf:url);body.append(Data(count:9*16000))
        var riff=UInt32(body.count-8).littleEndian,pcm=UInt32(body.count-44).littleEndian
        withUnsafeBytes(of:&riff) { body.replaceSubrange(4..<8,with:$0) };withUnsafeBytes(of:&pcm) { body.replaceSubrange(40..<44,with:$0) }
        try body.write(to:url)
        let coordinator=PlaybackCoordinator(),store=try UserStore(url:root.appendingPathComponent("user.sqlite"))
        await coordinator.load(ContentItem(id:"scrub-audio",title:"Test only",kind:.audio,source:.local,addedAt:"",mediaKey:"audio.wav",durationMs:10000),store:store,rate:1,onSave:{},resolve:{PlaybackMedia(url:url)})
        return coordinator
    }
    func testAudioScrubWithoutEndCallbackKeepsPublishedPositionLiveInSameSession() async throws {
        let coordinator=try await audio(),state=PlaybackControlState(coordinator:coordinator),player=coordinator.player
        defer { coordinator.unload() }
        let advanced=expectation(description:"published slider position continues after scrub")
        var observed: [Double]=[]
        let observation=state.$position.sink { value in
            if value>6.5 { observed.append(value);if observed.count == 2 { advanced.fulfill() } }
        }
        coordinator.play()
        state.editingChanged(true);state.setPosition(6.3)
        // A cancelled/replaced native edit can omit onEditingChanged(false). The
        // slider setter must still seek and then keep publishing the live clock.
        await fulfillment(of:[advanced],timeout:3)
        XCTAssertTrue(coordinator.player === player);XCTAssertEqual(coordinator.item?.id,"scrub-audio")
        XCTAssertGreaterThan(coordinator.clock.position,6.5);XCTAssertGreaterThan(state.position,6.5)
        XCTAssertEqual(state.position,coordinator.clock.position,accuracy:0.25)
        observation.cancel()
    }
    func testNormalAudioScrubAndFollowingSkipKeepPublishedPositionLive() async throws {
        let coordinator=try await audio(),state=PlaybackControlState(coordinator:coordinator)
        defer { coordinator.unload() }
        let advanced=expectation(description:"normal scrub and skip publish")
        var reached=false
        let observation=state.$position.sink { value in if value>7.4,!reached { reached=true;advanced.fulfill() } }
        coordinator.play();state.editingChanged(true);state.setPosition(6.3);state.editingChanged(false)
        coordinator.seek(7.2)
        await fulfillment(of:[advanced],timeout:3)
        XCTAssertEqual(state.position,coordinator.clock.position,accuracy:0.25)
        observation.cancel()
    }
    func testMediaCacheClearPreservesEachStoredPlaybackPreference() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:root) }
        let store=try UserStore(url:root.appendingPathComponent("user.sqlite")),cache=try MediaCache(directory:root.appendingPathComponent("MediaCache"))
        let preferences=["subtitle.en":"true","subtitle.zh":"true","transcript.follow":"true","lookup.pause":"true","playback.speed":"1.25","cache.media.limit":String(MediaCache.defaultLimit),"review.reminder":"false"]
        for (key,value) in preferences { try store.setSetting(key,value:value) }
        let h=try cache.open(mediaID:"test",version:"1",fileExtension:"mp3")
        try cache.accept(h,status:200,start:0,total:20,etag:nil,contentType:nil);try cache.write(Data(count:20),at:0,to:h)
        let coordinator=PlaybackCoordinator();coordinator.stopCaching();try cache.clear()
        XCTAssertEqual(cache.usage,0)
        for (key,value) in preferences { XCTAssertEqual(try store.setting(key),value,key) }
    }
    func testRateTextAndAccessibilityPublishBothDirections() {
        let coordinator=PlaybackCoordinator(),state=PlaybackControlState(coordinator:coordinator)
        var text: [String]=[]
        let observation=state.$rateText.sink { text.append($0) }
        XCTAssertEqual(state.rateText,"1x")
        coordinator.rate=1.5
        XCTAssertEqual(state.rateText,"1.5x");XCTAssertEqual(state.rateAccessibilityLabel,"播放速度 1.5x")
        coordinator.rate=1
        XCTAssertEqual(state.rateText,"1x");XCTAssertEqual(state.rateAccessibilityLabel,"播放速度 1x")
        XCTAssertEqual(Array(text.suffix(2)),["1.5x","1x"])
        coordinator.rate=1.25
        XCTAssertEqual(state.rateText,"1.25x");XCTAssertEqual(state.rateAccessibilityLabel,"播放速度 1.25x")
        observation.cancel()
    }

    func testSentenceNavigationBoundariesPausedCueAndChineseFallback() {
        let player=PlaybackCoordinator()
        let cues=SubtitleTimeline.merge(english:SRTParser.parse("1\n00:00:01,000 --> 00:00:02,000\nOne\n\n2\n00:00:03,000 --> 00:00:04,000\nTwo"),chinese:[])
        XCTAssertFalse(player.hasSentenceNavigation)
        player.sentence(1);XCTAssertEqual(player.clock.position,0)
        player.cues=cues
        player.sentence(1);XCTAssertEqual(player.clock.position,1)
        player.sentence(-1);XCTAssertEqual(player.clock.position,1);XCTAssertEqual(player.clock.cueIndex,0)
        player.sentence(1);XCTAssertEqual(player.clock.position,3);XCTAssertEqual(player.clock.cueIndex,1)
        player.sentence(1);XCTAssertEqual(player.clock.position,3);XCTAssertFalse(player.clock.playing)
        player.cues=[];player.chineseCues=cues;player.sentence(-1)
        XCTAssertTrue(player.hasSentenceNavigation);XCTAssertEqual(player.clock.position,1)
    }
    func testSentenceNavigationPreservesPlayingIntent() async throws {
        let player=try await audio();defer { player.unload() }
        player.cues=SubtitleTimeline.merge(english:SRTParser.parse("1\n00:00:01,000 --> 00:00:02,000\nOne\n\n2\n00:00:03,000 --> 00:00:04,000\nTwo"),chinese:[])
        player.play();player.sentence(1);XCTAssertTrue(player.clock.playing)
        player.pause();player.sentence(-1);XCTAssertFalse(player.clock.playing)
    }

    func testSeekPresentationStateTracksLatestRequestAndPlaybackIntent() async throws {
        let coordinator=try await audio();defer { coordinator.unload() }
        for _ in 0..<100 where coordinator.clock.seeking { try await Task.sleep(for:.milliseconds(10)) }
        let revision=coordinator.clock.seekRevision
        coordinator.seek(6);XCTAssertTrue(coordinator.clock.seeking);XCTAssertEqual(coordinator.clock.seekRevision,revision+1)
        coordinator.seek(2);XCTAssertTrue(coordinator.clock.seeking);XCTAssertEqual(coordinator.clock.seekRevision,revision+2)
        XCTAssertEqual(coordinator.clock.position,2)
        for _ in 0..<100 where coordinator.clock.seeking { try await Task.sleep(for:.milliseconds(10)) }
        XCTAssertFalse(coordinator.clock.seeking);XCTAssertFalse(coordinator.clock.playing)
        XCTAssertEqual(coordinator.player.currentTime().seconds,2,accuracy:0.01)
        coordinator.play();coordinator.seek(5)
        for _ in 0..<100 where coordinator.clock.seeking { try await Task.sleep(for:.milliseconds(10)) }
        XCTAssertFalse(coordinator.clock.seeking);XCTAssertTrue(coordinator.clock.playing)
        XCTAssertEqual(coordinator.clock.seekRevision,revision+3)
    }

    // Real 5s H.264/AAC/tx3g MP4, English subtitle marked default. Generated with
    // ffmpeg color + anullsrc + SRT ("Embedded uh - TEST ONLY"). Inline bytes keep
    // the same fixture available to SwiftPM and hosted iOS without App resources.
    private func embeddedSubtitleVideo() throws -> URL {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        addTeardownBlock { try? FileManager.default.removeItem(at:root) }
        let url=root.appendingPathComponent("embedded.mp4")
        let base64="""
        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
        ABXHAAAAAAAwaGRscgAAAAAAAAAAc2J0bAAAAAAAAAAAAAAAAFN1YnRpdGxlSGFuZGxlcgAAAAEUbWluZgAAAAxubWhkAAAAAAAA
        ACRkaW5mAAAAHGRyZWYAAAAAAAAAAQAAAAx1cmwgAAAAAQAAANxzdGJsAAAAZHN0c2QAAAAAAAAAAQAAAFR0eDNnAAAAAAAAAAEA
        AAAAAf8AAAD/AAAAAAAAAAAAAAAAAAEAEP////8AAAASZnRhYgABAAEFQXJpYWwAAAAUYnRydAAAAAAAAAA2AAAANgAAACBzdHRz
        AAAAAAAAAAIAAAABAD0JAAAAAAEAAAAAAAAAHHN0c2MAAAAAAAAAAQAAAAEAAAABAAAAAQAAABxzdHN6AAAAAAAAAAAAAAACAAAA
        GQAAAAIAAAAYc3RjbwAAAAAAAAACAAALvwAADIwAAABidWR0YQAAAFptZXRhAAAAAAAAACFoZGxyAAAAAAAAAABtZGlyYXBwbAAA
        AAAAAAAAAAAAAC1pbHN0AAAAJal0b28AAAAdZGF0YQAAAAEAAAAATGF2ZjYyLjEyLjEwMgAAAAhmcmVlAAAD021kYXQAAAKtBgX/
        /6ncRem95tlIt5Ys2CDZI+7veDI2NCAtIGNvcmUgMTY1IHIzMjIyIGIzNTYwNWEgLSBILjI2NC9NUEVHLTQgQVZDIGNvZGVjIC0g
        Q29weWxlZnQgMjAwMy0yMDI1IC0gaHR0cDovL3d3dy52aWRlb2xhbi5vcmcveDI2NC5odG1sIC0gb3B0aW9uczogY2FiYWM9MSBy
        ZWY9MyBkZWJsb2NrPTE6MDowIGFuYWx5c2U9MHgzOjB4MTEzIG1lPWhleCBzdWJtZT03IHBzeT0xIHBzeV9yZD0xLjAwOjAuMDAg
        bWl4ZWRfcmVmPTEgbWVfcmFuZ2U9MTYgY2hyb21hX21lPTEgdHJlbGxpcz0xIDh4OGRjdD0xIGNxbT0wIGRlYWR6b25lPTIxLDEx
        IGZhc3RfcHNraXA9MSBjaHJvbWFfcXBfb2Zmc2V0PS0yIHRocmVhZHM9MSBsb29rYWhlYWRfdGhyZWFkcz0xIHNsaWNlZF90aHJl
        YWRzPTAgbnI9MCBkZWNpbWF0ZT0xIGludGVybGFjZWQ9MCBibHVyYXlfY29tcGF0PTAgY29uc3RyYWluZWRfaW50cmE9MCBiZnJh
        bWVzPTMgYl9weXJhbWlkPTIgYl9hZGFwdD0xIGJfYmlhcz0wIGRpcmVjdD0xIHdlaWdodGI9MSBvcGVuX2dvcD0wIHdlaWdodHA9
        MiBrZXlpbnQ9MjUwIGtleWludF9taW49MSBzY2VuZWN1dD00MCBpbnRyYV9yZWZyZXNoPTAgcmNfbG9va2FoZWFkPTQwIHJjPWNy
        ZiBtYnRyZWU9MSBjcmY9MjMuMCBxY29tcD0wLjYwIHFwbWluPTAgcXBtYXg9NjkgcXBzdGVwPTQgaXBfcmF0aW89MS40MCBhcT0x
        OjEuMDAAgAAAABVliIQAF//+99S3zLLuByK2C4Y/o/8AAAAJQZokbEFf/tbg3gIATGF2YzYyLjI4LjEwMgACMEAOAAAACEGeQniC
        3xsxARggBwAXRW1iZWRkZWQgdWggLSBURVNUIE9OTFkBGCAHARggBwEYIAcBGCAHARggBwEYIAcBGCAHAAAACAGeYXRBXxwwARgg
        BwEYIAcBGCAHARggBwEYIAcBGCAHARggBwEYIAcAAAAIAZ5jakFfHDEBGCAHARggBwEYIAcBGCAHARggBwEYIAcBGCAHARggBwEY
        IAcBGCAHARggBwEYIAcBGCAHARggBwEYIAcBGCAHARggBwEYIAcBGCAHARggBwEYIAcBGCAHARggBwEYIAcAAA==
        """
        try XCTUnwrap(Data(base64Encoded:base64,options:.ignoreUnknownCharacters)).write(to:url)
        return url
    }
    private func ready(_ item: AVPlayerItem) async throws {
        let deadline=Date().addingTimeInterval(5)
        while item.status == .unknown && Date()<deadline { try await Task.sleep(for:.milliseconds(20)) }
        XCTAssertEqual(item.status,.readyToPlay,"Fixture must actually be playable: \(String(describing:item.error))")
    }
    private func preferSystemSubtitles(_ player: AVPlayer,language: String="en") {
        player.setMediaSelectionCriteria(AVPlayerMediaSelectionCriteria(preferredLanguages:[language],preferredMediaCharacteristics:[]),forMediaCharacteristic:.legible)
    }
    func testEmbeddedLegibleTrackStaysUnselectedAcrossItemsReloadAndAutomaticCriteriaChanges() async throws {
        let url=try embeddedSubtitleVideo(),coordinator=PlaybackCoordinator()
        defer { coordinator.unload() }
        preferSystemSubtitles(coordinator.player)
        // Prove that the fixture contains a selectable track and the control player
        // really selects it under the same automatic criteria (no vacuous nil pass).
        let asset=AVURLAsset(url:url)
        let loadedGroup=try await asset.loadMediaSelectionGroup(for:.legible),group=try XCTUnwrap(loadedGroup)
        XCTAssertFalse(group.options.isEmpty);XCTAssertTrue(group.allowsEmptySelection)
        // AVFoundation may expose both full and forced-only options for one tx3g track.
        let control=AVPlayer(playerItem:AVPlayerItem(asset:asset));preferSystemSubtitles(control)
        let controlItem=try XCTUnwrap(control.currentItem)
        try await ready(controlItem)
        XCTAssertNotNil(controlItem.currentMediaSelection.selectedMediaOption(in:group))
        control.replaceCurrentItem(with:nil)
        let srt="1\n00:00:00,000 --> 00:00:04,000\nApp er - TEST ONLY"
        for (id,force) in [("A",false),("B",false),("C",false),("A",false),("A",true)] {
            let item=ContentItem(id:id,title:id,kind:.video,source:.local,addedAt:"",mediaKey:url.lastPathComponent,durationMs:5000)
            let previous=coordinator.player.currentItem
            await coordinator.load(item,store:nil,rate:1,force:force,onSave:{},resolve:{PlaybackMedia(url:url,english:srt)})
            XCTAssertNil(coordinator.error)
            let playback=try XCTUnwrap(coordinator.player.currentItem)
            XCTAssertFalse(playback === previous)
            let loadedLegible=try await playback.asset.loadMediaSelectionGroup(for:.legible),legible=try XCTUnwrap(loadedLegible)
            XCTAssertFalse(legible.options.isEmpty)
            XCTAssertTrue(try XCTUnwrap(playback.outputs.compactMap { $0 as? AVPlayerItemLegibleOutput }.first).suppressesPlayerRendering)
            try await ready(playback)
            XCTAssertNil(playback.currentMediaSelection.selectedMediaOption(in:legible),"\(id), force=\(force)")
            XCTAssertEqual(coordinator.cues.first?.english,"App er - TEST ONLY")
            // Criteria updates must not silently undo the item's explicit Off choice.
            preferSystemSubtitles(coordinator.player,language:"zh")
            preferSystemSubtitles(coordinator.player)
            coordinator.play()
            try await Task.sleep(for:.milliseconds(350))
            XCTAssertNil(playback.currentMediaSelection.selectedMediaOption(in:legible))
            XCTAssertEqual(playback.status,.readyToPlay)
            XCTAssertGreaterThan(coordinator.player.currentTime().seconds,0)
            coordinator.pause()
        }
        XCTAssertTrue(coordinator.player.appliesMediaSelectionCriteriaAutomatically,"Audio selection must retain the system policy")
    }

    func testFailedVideoReconnectAlsoDisablesEmbeddedLegibleTrack() async throws {
        let url=try embeddedSubtitleVideo(),coordinator=PlaybackCoordinator()
        defer { coordinator.unload() }
        preferSystemSubtitles(coordinator.player)
        var refreshes=0
        let missing=url.deletingLastPathComponent().appendingPathComponent("missing.mp4")
        let item=ContentItem(id:"retry",title:"Retry",kind:.video,source:.r2,addedAt:"",mediaKey:"retry.mp4",durationMs:5000)
        await coordinator.load(item,store:nil,rate:1,onSave:{},resolve:{
            PlaybackMedia(url:missing,refreshURL:{ refreshes+=1;return url })
        })
        let deadline=Date().addingTimeInterval(5)
        while Date()<deadline {
            if let current=coordinator.player.currentItem,
               (current.asset as? AVURLAsset)?.url == url,current.status == .readyToPlay { break }
            try await Task.sleep(for:.milliseconds(20))
        }
        XCTAssertEqual(refreshes,1);XCTAssertNil(coordinator.error)
        let replacement=try XCTUnwrap(coordinator.player.currentItem)
        XCTAssertEqual((replacement.asset as? AVURLAsset)?.url,url)
        XCTAssertEqual(replacement.status,.readyToPlay)
        let loaded=try await replacement.asset.loadMediaSelectionGroup(for:.legible),group=try XCTUnwrap(loaded)
        XCTAssertFalse(group.options.isEmpty)
        XCTAssertNil(replacement.currentMediaSelection.selectedMediaOption(in:group))
        XCTAssertTrue(try XCTUnwrap(replacement.outputs.compactMap { $0 as? AVPlayerItemLegibleOutput }.first).suppressesPlayerRendering)
        preferSystemSubtitles(coordinator.player)
        coordinator.play();try await Task.sleep(for:.milliseconds(350))
        XCTAssertGreaterThan(coordinator.player.currentTime().seconds,0)
        XCTAssertNil(replacement.currentMediaSelection.selectedMediaOption(in:group))
    }
    func testVideoWithoutLegibleTrackAndAudioKeepPlaying() async throws {
        let url=try embeddedSubtitleVideo(),source=AVURLAsset(url:url),composition=AVMutableComposition()
        let duration=try await source.load(.duration)
        for type in [AVMediaType.video,.audio] {
            let tracks=try await source.loadTracks(withMediaType:type),track=try XCTUnwrap(tracks.first)
            let copy=try XCTUnwrap(composition.addMutableTrack(withMediaType:type,preferredTrackID:kCMPersistentTrackID_Invalid))
            try copy.insertTimeRange(CMTimeRange(start:.zero,duration:duration),of:track,at:.zero)
        }
        let plain=url.deletingLastPathComponent().appendingPathComponent("plain.mp4")
        let exporter=try XCTUnwrap(AVAssetExportSession(asset:composition,presetName:AVAssetExportPresetPassthrough))
        exporter.outputURL=plain;exporter.outputFileType = .mp4
        await exporter.export()
        XCTAssertEqual(exporter.status,.completed,"\(String(describing:exporter.error))")
        let coordinator=PlaybackCoordinator();defer { coordinator.unload() }
        let item=ContentItem(id:"plain",title:"Plain",kind:.video,source:.local,addedAt:"",mediaKey:"plain.mp4",durationMs:5000)
        await coordinator.load(item,store:nil,rate:1,onSave:{},resolve:{PlaybackMedia(url:plain)})
        let playback=try XCTUnwrap(coordinator.player.currentItem)
        try await ready(playback)
        let group=try await playback.asset.loadMediaSelectionGroup(for:.legible)
        XCTAssertNil(group)
        coordinator.play();try await Task.sleep(for:.milliseconds(350))
        XCTAssertGreaterThan(coordinator.player.currentTime().seconds,0)
        let audio=try await audio();defer { audio.unload() }
        let audioItem=try XCTUnwrap(audio.player.currentItem)
        XCTAssertTrue(audioItem.outputs.compactMap { $0 as? AVPlayerItemLegibleOutput }.isEmpty)
        XCTAssertTrue(audio.player.appliesMediaSelectionCriteriaAutomatically)
        audio.play();try await Task.sleep(for:.milliseconds(350))
        XCTAssertGreaterThan(audio.player.currentTime().seconds,0)
    }

}
