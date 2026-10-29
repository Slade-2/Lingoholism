import XCTest
import AVFoundation
import SwiftUI
import LingoCore
@testable import LingoholismiOS

@MainActor final class VocabularyReviewTests: XCTestCase {
    private func model() -> (IOSAppModel,URL) {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at:root) }
        return (IOSAppModel(dataDirectory:root.appendingPathComponent("User"),cacheDirectory:root.appendingPathComponent("Cache")),root)
    }
    private func save(_ lemma: String,store: UserStore,mediaID: String?=nil) throws {
        try store.saveVocabulary(VocabularyEntry(lemma:lemma,displayForm:lemma,definition:nil,explanation:nil,sentenceEN:"A test sentence.",sentenceZH:"测试原句。",mediaID:mediaID,cueID:mediaID == nil ? nil : "test-cue",startMs:300,endMs:900))
    }
    func testFourRatingActionsCommitCoreScheduleAndRefreshBadge() throws {
        let (model,_)=model(),store=try XCTUnwrap(model.repository?.store)
        for word in ["again","hard","good","easy"] { try save(word,store:store) }
        let now=Date().addingTimeInterval(1);model.startReview(now:now)
        XCTAssertEqual(model.due,4);model.grade(.good,now:now);XCTAssertEqual(model.due,4)
        for rating in ReviewRating.allCases {
            let word=try XCTUnwrap(model.review.current),expected=SRSScheduler().nextState(word.review,rating:rating)
            model.review.revealed=true;model.grade(rating,now:now)
            let updated=try XCTUnwrap(store.vocabularyRecords().first{$0.id == word.id})
            XCTAssertEqual(updated.review,expected)
            XCTAssertEqual(updated.dueAt.timeIntervalSince1970,now.addingTimeInterval(expected.interval).timeIntervalSince1970,accuracy:1)
            XCTAssertEqual(model.due,4-model.review.finished)
        }
        XCTAssertNil(model.review.current);XCTAssertEqual(model.review.finished,4)
        XCTAssertEqual(try store.reviewSummary(now:now).ratings,4)
    }
    func testManualDictionaryAdditionNormalizesAndIsIdempotent() async throws {
        let (model,_)=model(),dictionary=try XCTUnwrap(model.dictionary)
        let result=try await dictionary.lookup("ran")
        let definition=try XCTUnwrap(result)
        XCTAssertEqual(definition.word,"run")
        try model.addWord(definition,displayForm:"ran");try model.addWord(definition,displayForm:"RUN")
        XCTAssertEqual(model.words,1);XCTAssertEqual(model.due,1)
        let word=try XCTUnwrap(model.vocabulary.first)
        XCTAssertEqual(word.lemma,"run");XCTAssertEqual(word.displayForm,"ran");XCTAssertNil(word.mediaID)
        XCTAssertEqual(word.chinese,definition.chinese);XCTAssertFalse(model.canReplay(word))
    }
    func testStarDeleteKeepsReviewHistory() throws {
        let (model,_)=model(),store=try XCTUnwrap(model.repository?.store)
        try save("example",store:store);model.startReview()
        let word=try XCTUnwrap(model.review.current);model.star(word)
        XCTAssertTrue(try XCTUnwrap(model.vocabulary.first).starred)
        model.review.revealed=true;model.grade(.again)
        XCTAssertTrue(model.deleteWord(word));XCTAssertEqual(model.words,0);XCTAssertEqual(model.due,0)
        XCTAssertEqual(try store.reviewSummary().words,1)
    }
    func testDetailSourceReplayRoutesSeeksAndStopsUsingSharedPlayer() async throws {
        let (model,root)=model(),store=try XCTUnwrap(model.repository?.store)
        let url=root.appendingPathComponent("sentence.wav"),format=AVAudioFormat(standardFormatWithSampleRate:16000,channels:1)!
        do {
            let file=try AVAudioFile(forWriting:url,settings:format.settings),buffer=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:48000)!
            buffer.frameLength=48000
            for i in 0..<48000 { buffer.floatChannelData![0][i]=0 }
            try file.write(from:buffer)
        }
        try await model.repository?.importMedia(url,selected:[url]);model.snapshot()
        let item=try XCTUnwrap(model.items.first);try save("sentence",store:store,mediaID:item.id);model.refreshVocabulary()
        model.speed=1.25
        let word=try XCTUnwrap(model.vocabulary.first),player=model.playback.player
        XCTAssertTrue(model.canReplay(word))
        let replayed=await model.replay(word);XCTAssertTrue(replayed)
        XCTAssertEqual(model.playback.rate,1.25);XCTAssertEqual(model.selectedContentID,item.id);XCTAssertTrue(model.playback.player === player)
        XCTAssertEqual(model.playback.clock.position,0.3,accuracy:0.2)
        try await Task.sleep(for:.seconds(1.2))
        XCTAssertFalse(model.playback.clock.playing);XCTAssertEqual(model.playback.clock.position,0.9,accuracy:0.3)
        model.remove(item);XCTAssertFalse(model.canReplay(word))
        let missing=await model.replay(word);XCTAssertFalse(missing);XCTAssertNotNil(model.vocabularyError)
    }
    func testDetailAIUsesExactSentenceCacheWithoutAKey() async throws {
        let (model,_)=model(),store=try XCTUnwrap(model.repository?.store)
        try save("example",store:store);model.refreshVocabulary()
        let word=try XCTUnwrap(model.vocabulary.first)
        try store.cacheExplanation("Cached context",lemma:word.lemma,sentence:word.sentenceEN)
        let result=try await model.explain(word);XCTAssertEqual(result,"Cached context")
    }
    func testDefaultSpeedImmediatelyUpdatesExistingPlayerAndPersists() throws {
        let (model,root)=model()
        model.playback.rate=0.5;model.speed=1.25
        XCTAssertEqual(model.playback.rate,1.25)
        XCTAssertEqual(try model.repository?.store.setting("playback.speed"),"1.25")
        let reopened=IOSAppModel(dataDirectory:root.appendingPathComponent("User"),cacheDirectory:root.appendingPathComponent("Cache"))
        XCTAssertEqual(reopened.speed,1.25)
    }
    func testNewSelectionRejectsStalePlayerPageLoadsAndKeepsItsOwnState() async throws {
        let (model,root)=model(),store=try XCTUnwrap(model.repository?.store)
        defer { model.playback.unload() }
        let format=try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate:16000,channels:1))
        for name in ["First","Second"] {
            let url=root.appendingPathComponent(name+".wav")
            do {
                let file=try AVAudioFile(forWriting:url,settings:format.settings)
                let buffer=try XCTUnwrap(AVAudioPCMBuffer(pcmFormat:format,frameCapacity:48000))
                buffer.frameLength=48000
                for i in 0..<48000 { buffer.floatChannelData![0][i]=0 }
                try file.write(from:buffer)
            }
            let subtitle=root.appendingPathComponent(name+".en.srt")
            try "1\n00:00:00,000 --> 00:00:03,000\n\(name) caption".write(to:subtitle,atomically:true,encoding:.utf8)
            try await model.repository?.importMedia(url,selected:[url,subtitle])
        }
        model.snapshot()
        let first=try XCTUnwrap(model.items.first { $0.title == "First" })
        let second=try XCTUnwrap(model.items.first { $0.title == "Second" })
        try store.savePlayback(mediaID:second.id,positionMs:1200,durationMs:3000,completed:false,seconds:0)
        try model.repository?.reload();model.snapshot()
        let savedSecond=try XCTUnwrap(model.items.first { $0.id == second.id })
        let player=model.playback.player
        model.open(first);await model.loadPlayer(first)
        XCTAssertEqual(model.playback.cues.first?.english,"First caption")
        model.open(savedSecond);await model.loadPlayer(savedSecond)
        XCTAssertEqual(model.playback.item?.id,second.id)
        XCTAssertEqual(model.playback.cues.first?.english,"Second caption")
        XCTAssertEqual(model.playback.clock.position,1.2,accuracy:0.2)
        let source=try XCTUnwrap(model.playback.player.currentItem)
        // Simulate the retained Learn page starting its old task, including Retry.
        await model.loadPlayer(first)
        await model.loadPlayer(first,force:true)
        XCTAssertEqual(model.selectedContentID,second.id)
        XCTAssertEqual(model.playback.item?.id,second.id)
        XCTAssertEqual(model.playback.cues.first?.english,"Second caption")
        XCTAssertEqual(model.playback.clock.position,1.2,accuracy:0.2)
        XCTAssertTrue(model.playback.player.currentItem === source)
        XCTAssertTrue(model.playback.player === player)
    }
    func testRetainedTranscriptRowRendersWhenNewMediaClearsTimeline() throws {
        let (model,_)=model()
        model.playback.freezeClockForPreview()
        let cue=try XCTUnwrap(SubtitleTimeline.merge(english:SRTParser.parse("1\n00:00:00,000 --> 00:00:03,000\nOld media caption"),chinese:[]).first)
        model.playback.cues=[cue]
        let departingRow=IOSTranscriptRow(cue:cue,index:0,coordinator:model.playback)
        // The row remains in SwiftUI's outgoing tree after the next load clears cues.
        model.playback.cues=[]
        let renderer=ImageRenderer(content:departingRow.environmentObject(model).frame(width:320))
        XCTAssertNotNil(renderer.uiImage)
    }
}
