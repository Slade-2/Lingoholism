import XCTest
import LingoCore
import AVFoundation
@testable import LingoVisualQA

@MainActor final class ReviewFlowTests: XCTestCase {
    private func model() -> AppModel {
        let path=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at:path) }
        return AppModel(dataDirectory:path,lookup:WordLookupModel(loadSecrets:{ ServiceSecrets() }))
    }
    private func add(_ word: String,to model: AppModel) throws {
        try model.store!.saveVocabulary(VocabularyEntry(lemma:word,displayForm:word,definition:nil,explanation:nil,sentenceEN:"",sentenceZH:"",mediaID:nil,cueID:nil,startMs:nil,endMs:nil));model.refreshVocabulary()
    }
    func testRevealRequiredAndQueueCountsTrackCommittedGrade() throws {
        let model=model();try add("one",to:model);try add("two",to:model)
        let review=model.review;review.start(model:model)
        XCTAssertEqual(review.queue.count,2);XCTAssertFalse(review.revealed)
        review.grade(.good,model:model)
        XCTAssertEqual(review.finished,0);XCTAssertEqual(model.due,2)
        review.revealed=true;review.grade(.good,model:model)
        XCTAssertEqual(review.finished,1);XCTAssertEqual(review.queue.count,1);XCTAssertFalse(review.revealed)
        XCTAssertEqual(model.words,2);XCTAssertEqual(model.due,1)
        review.revealed=true;review.grade(.easy,model:model)
        XCTAssertNil(review.current);XCTAssertEqual(review.finished,2);XCTAssertEqual(model.due,0)
        XCTAssertEqual(model.todayReview?.words,2)
    }
    func testQueueSurvivesNavigationAndMissingSourcesHideReplay() throws {
        let model=model();try add("word",to:model)
        model.review.start(model:model);model.review.revealed=true
        let id=model.review.current?.id
        model.route = .library;model.route = .review;model.review.start(model:model)
        XCTAssertEqual(model.review.current?.id,id);XCTAssertTrue(model.review.revealed)
        XCTAssertFalse(model.canReplay(try XCTUnwrap(model.vocabulary.first)))
        model.deleteWord(model.vocabulary[0]);model.review.start(model:model)
        XCTAssertNil(model.review.current)
    }
    func testNewDayResetsCompletionAndDeletedCurrentDoesNotRevealNextCard() throws {
        let model=model();try add("one",to:model);try add("two",to:model)
        model.review.start(model:model);model.review.revealed=true
        let current=try XCTUnwrap(model.review.current)
        model.deleteWord(current);model.review.start(model:model)
        XCTAssertNotNil(model.review.current);XCTAssertFalse(model.review.revealed)
        model.review.revealed=true;model.review.grade(.good,model:model)
        XCTAssertEqual(model.review.finished,1)
        model.review.start(model:model,now:Calendar.current.date(byAdding:.day,value:2,to:Date())!)
        XCTAssertEqual(model.review.finished,0);XCTAssertFalse(model.review.revealed)
    }
    func testOriginalSentenceUsesSharedPlayerAndStopsAtEndAndSeekCancelsBoundary() async throws {
        let model=model(),folder=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        addTeardownBlock { try? FileManager.default.removeItem(at:folder) }
        let url=folder.appendingPathComponent("fixture.wav"),format=AVAudioFormat(standardFormatWithSampleRate:16000,channels:1)!
        do {
        let file=try AVAudioFile(forWriting:url,settings:format.settings)
        let buffer=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:48000)!;buffer.frameLength=48000
        for i in 0..<48000 { buffer.floatChannelData![0][i]=0 }
        try file.write(from:buffer)
        }
        let item=ContentItem(id:UUID().uuidString,title:"Isolated audio fixture",kind:.audio,source:.local,addedAt:ISO8601DateFormatter().string(from:Date()),mediaKey:"",durationMs:3000,bookmark:try LocalContentImporter.bookmark(url))
        model.selectedMedia=item;model.route = .audio
        let coordinator=model.playback,player=coordinator.player
        await coordinator.load(item,model:model)
        for _ in 0..<200 { if player.currentItem?.status == .readyToPlay { break };try await Task.sleep(for:.milliseconds(10)) }
        XCTAssertNil(coordinator.error)
        XCTAssertEqual(player.currentItem?.status,.readyToPlay)
        await coordinator.playSentence(startMs:500,endMs:900)
        for _ in 0..<200 { if !coordinator.clock.playing { break };try await Task.sleep(for:.milliseconds(10)) }
        XCTAssertFalse(coordinator.clock.playing);XCTAssertEqual(coordinator.clock.position,0.9,accuracy:0.25)
        XCTAssertTrue(coordinator.player === player)
        await coordinator.playSentence(startMs:0,endMs:300)
        coordinator.seek(1)
        try await Task.sleep(for:.milliseconds(500))
        XCTAssertTrue(coordinator.clock.playing)
        coordinator.cancelSentencePlayback();coordinator.pause()
        XCTAssertFalse(coordinator.clock.playing)
    }
    func testSaveLookupRefreshesSharedVocabularyAndSelection() async throws {
        let model=model()
        // Isolated cache/data only; no Keychain or network is involved.
        let cues=SubtitleTimeline.merge(english:SRTParser.parse("1\n00:00:01,000 --> 00:00:04,000\nchaotic"),chinese:[])
        model.lookup.select(anchor:"test",cue:cues[0],offset:0,model:model)
        for _ in 0..<200 { if !model.lookup.loading { break };try await Task.sleep(for:.milliseconds(10)) }
        model.lookup.save(model:model)
        XCTAssertEqual(model.vocabulary.count,1);XCTAssertEqual(model.selectedVocabularyID,model.vocabulary[0].id)
        XCTAssertEqual(model.words,1);XCTAssertEqual(model.due,1)
    }
}
