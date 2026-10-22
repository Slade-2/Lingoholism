import XCTest
import AVFoundation
@testable import LingoCore

@MainActor final class PlayerIntegrationTests: XCTestCase {
    func setup() async throws -> (PlaybackCoordinator,UserStore,DictionaryWorker) {
        let helper=IOSFoundationTests(),root=try helper.directory(),store=try UserStore(url:root.appendingPathComponent("user.sqlite")),url=root.appendingPathComponent("audio.wav")
        addTeardownBlock { try? FileManager.default.removeItem(at:root) }
        try helper.wave(url)
        let player=PlaybackCoordinator(),item=ContentItem(id:"test",title:"Test only",kind:.audio,source:.local,addedAt:"",mediaKey:"audio.wav",durationMs:1000)
        await player.load(item,store:store,rate:1,onSave:{},resolve:{ PlaybackMedia(url:url) })
        let dictionaryURL: URL
        #if os(iOS)
        dictionaryURL=try XCTUnwrap(Bundle.main.url(forResource:"ecdict",withExtension:"sqlite"))
        #else
        dictionaryURL=URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("DictionaryData/ecdict.sqlite")
        #endif
        return (player,store,DictionaryWorker(url:dictionaryURL))
    }
    func cue(_ sentence: String="We figure out why.") -> BilingualCue { SubtitleTimeline.merge(english:SRTParser.parse("1\n00:00:00,000 --> 00:00:01,000\n"+sentence),chinese:SRTParser.parse("1\n00:00:00,000 --> 00:00:01,000\n我们想明白。"))[0] }
    func testSheetWiringPlayingPausedAndDismissOnce() async throws {
        let (player,store,worker)=try await setup();defer { player.unload() }
        let lookup=PlayerLookupSession(playback:player,store:store,worker:worker,loadSecrets:{ XCTFail("dictionary must be local");return ServiceSecrets() })
        player.play();XCTAssertTrue(player.clock.playing)
        await lookup.select(cue:cue(),offset:3,pause:true)
        XCTAssertFalse(player.clock.playing);XCTAssertEqual(lookup.lemma,"figure out");XCTAssertTrue(lookup.presented)
        lookup.close();XCTAssertTrue(player.clock.playing)
        player.pause();lookup.close();XCTAssertFalse(player.clock.playing)
        await lookup.select(cue:cue(),offset:3,pause:true);lookup.close();XCTAssertFalse(player.clock.playing)
    }
    func testSheetManualCommandsNavigationAndDisabledPreference() async throws {
        let (player,store,worker)=try await setup();defer { player.unload() }
        let lookup=PlayerLookupSession(playback:player,store:store,worker:worker,loadSecrets:{ServiceSecrets()})
        player.play();await lookup.select(cue:cue(),offset:3,pause:true)
        player.setPlaying(true);player.setPlaying(false);lookup.close();XCTAssertFalse(player.clock.playing)
        player.play();await lookup.select(cue:cue(),offset:3,pause:true);lookup.close(allowResume:false);XCTAssertFalse(player.clock.playing)
        player.play();await lookup.select(cue:cue(),offset:3,pause:false);XCTAssertTrue(player.clock.playing);lookup.close();XCTAssertTrue(player.clock.playing)
    }
    func testSheetSavesFullSourceIdempotentlyAndAICacheReadsNoKey() async throws {
        let (player,store,worker)=try await setup();defer { player.unload() }
        var reads=0,calls=0
        let lookup=PlayerLookupSession(playback:player,store:store,worker:worker,loadSecrets:{reads+=1;return ServiceSecrets(deepSeekKey:"TESTONLY")},request:{ _,_,_ in calls+=1;return "Test context" })
        await lookup.select(cue:cue(),offset:3,pause:true)
        XCTAssertEqual(reads,0);XCTAssertEqual(calls,0)
        await lookup.explain();lookup.save();lookup.save()
        let word=try XCTUnwrap(store.vocabulary(lemma:"figure out"))
        XCTAssertEqual(try store.counts().words,1);XCTAssertEqual(word["source_media_id"],"test");XCTAssertEqual(word["source_cue_id"],cue().id)
        XCTAssertEqual(word["sentence_en"],cue().english);XCTAssertEqual(word["sentence_zh"],cue().chinese);XCTAssertEqual(word["sentence_start_ms"],"0");XCTAssertEqual(word["sentence_end_ms"],"1000")
        await lookup.select(cue:cue(),offset:10,pause:true);await lookup.explain()
        XCTAssertEqual(reads,1);XCTAssertEqual(calls,1);XCTAssertEqual(lookup.ai,.ready("Test context",cached:true))
        lookup.close()
    }
    func testSharedNotesPersistAndProgressRestoresWithoutSeekCountingStudyTime() async throws {
        let (player,store,_)=try await setup();defer { player.unload() }
        let noteID=UUID().uuidString
        player.saveNote("one",id:noteID,timeMs:250);player.saveNote("two",id:noteID,timeMs:250)
        XCTAssertEqual(player.notes.count,1);XCTAssertEqual(player.notes.first?.text,"two")
        player.play();player.seek(0.6);player.pause();player.flush()
        let decorated=try store.decorate([try XCTUnwrap(player.item)])
        XCTAssertEqual(decorated.count,1);XCTAssertEqual(decorated.first?.positionMs,600)
        XCTAssertLessThan(try store.dailySeconds().values.reduce(0,+),0.5)
        player.deleteNote(try XCTUnwrap(player.notes.first));XCTAssertTrue(try store.notes(mediaID:"test").isEmpty)
    }
    func testInterruptionResumesOnlyWithSystemPermissionAndUnchangedIntent() {
        var session=PlaybackInterruptionSession()
        session.begin(mediaID:"a",playing:true,revision:1);XCTAssertTrue(session.end(mediaID:"a",revision:1,shouldResume:true))
        XCTAssertFalse(session.end(mediaID:"a",revision:1,shouldResume:true))
        for (playing,id,revision,allowed) in [(false,"a",1,true),(true,"b",1,true),(true,"a",2,true),(true,"a",1,false)] {
            session.begin(mediaID:"a",playing:playing,revision:1);XCTAssertFalse(session.end(mediaID:id,revision:revision,shouldResume:allowed))
        }
    }
    func testChangingMediaCannotResumeOldSheetPlayback() async throws {
        let (player,store,worker)=try await setup();defer { player.unload() }
        let lookup=PlayerLookupSession(playback:player,store:store,worker:worker,loadSecrets:{ServiceSecrets()})
        let url=try XCTUnwrap(player.player.currentItem?.asset as? AVURLAsset).url
        player.play();await lookup.select(cue:cue(),offset:3,pause:true)
        var other=try XCTUnwrap(player.item);other.id="another"
        await player.load(other,store:store,rate:1,onSave:{},resolve:{PlaybackMedia(url:url)})
        lookup.close();XCTAssertFalse(player.clock.playing);XCTAssertEqual(player.item?.id,"another")
    }
    func testLateAIResultCannotOverwriteAnotherWordOrReopenDismissedSheet() async throws {
        let (player,store,worker)=try await setup();defer { player.unload() }
        let started=expectation(description:"request started")
        let lookup=PlayerLookupSession(playback:player,store:store,worker:worker,loadSecrets:{ServiceSecrets(deepSeekKey:"TESTONLY")},request:{ _,word,_ in started.fulfill();try await Task.sleep(for:.milliseconds(50));return word })
        await lookup.select(cue:cue(),offset:3,pause:true)
        let request=Task { await lookup.explain() }
        await fulfillment(of:[started],timeout:2)
        await lookup.select(cue:cue("It's chaotic."),offset:5,pause:true)
        lookup.close(allowResume:false);await request.value
        XCTAssertEqual(lookup.lemma,"chaotic");XCTAssertEqual(lookup.ai,.idle);XCTAssertFalse(lookup.presented)
    }

}
