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

}
