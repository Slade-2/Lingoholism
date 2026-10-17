import XCTest
@testable import LingoCore

final class ReviewTests: XCTestCase {
    private func path() throws -> URL {
        let folder=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        addTeardownBlock { try? FileManager.default.removeItem(at:folder) }
        return folder.appendingPathComponent("user.sqlite")
    }
    private func entry(_ lemma: String) -> VocabularyEntry {
        VocabularyEntry(lemma:lemma,displayForm:lemma,definition:nil,explanation:"fixture context",sentenceEN:"fixture sentence",sentenceZH:"测试原句",mediaID:"fixture-media",cueID:"fixture-cue",startMs:1000,endMs:4000)
    }
    func testSchedulingDependsOnHistoryAndOrderedGrades() {
        let scheduler=SRSScheduler()
        for state in [ReviewState(),ReviewState(interval:86400*12,ease:2.2,repetitions:6,lapses:2)] {
            let intervals=ReviewRating.allCases.map { scheduler.nextInterval(state:state,rating:$0) }
            XCTAssertTrue(zip(intervals,intervals.dropFirst()).allSatisfy { $0<$1 })
        }
        let new=ReviewState(),old=ReviewState(interval:86400*12,repetitions:6,lapses:3)
        XCTAssertNotEqual(scheduler.nextInterval(state:new,rating:.good),scheduler.nextInterval(state:old,rating:.good))
        let failed=scheduler.nextState(old,rating:.again)
        XCTAssertEqual(failed.repetitions,0);XCTAssertEqual(failed.lapses,4);XCTAssertLessThan(failed.interval,600+1)
        let good=scheduler.nextState(old,rating:.good)
        XCTAssertEqual(good.repetitions,7);XCTAssertGreaterThan(good.interval,old.interval)
    }
    func testRepeatedHardAndAgainCannotReduceEaseBelowFloor() {
        let scheduler=SRSScheduler();var state=ReviewState()
        for _ in 0..<50 { state=scheduler.nextState(state,rating:.hard);state=scheduler.nextState(state,rating:.again) }
        XCTAssertEqual(state.ease,1.3);XCTAssertEqual(state.lapses,50)
        XCTAssertEqual(state.interval,600)
    }
    func testGradeAtomicPersistenceSummaryAndRejectDuplicateBeforeDue() throws {
        let url=try path(),store=try UserStore(url:url)
        try store.saveVocabulary(entry("chaotic"))
        let word=try XCTUnwrap(store.vocabularyRecords().first),now=Date()
        let graded=try store.gradeVocabulary(id:word.id,rating:.good,now:now)
        XCTAssertEqual(graded.review.repetitions,1)
        XCTAssertEqual(graded.dueAt.timeIntervalSince1970.rounded(),now.addingTimeInterval(graded.review.interval).timeIntervalSince1970.rounded(),accuracy:1)
        XCTAssertEqual(try store.counts(now:now).due,0)
        XCTAssertEqual(try store.reviewSummary(now:now).ratings,1)
        XCTAssertThrowsError(try store.gradeVocabulary(id:word.id,rating:.easy,now:now))
        let reopened=try UserStore(url:url)
        XCTAssertEqual(try reopened.vocabularyRecords().first,graded)
        XCTAssertEqual(try reopened.reviewSummary(now:now).words,1)
        XCTAssertEqual(graded.mediaID,"fixture-media");XCTAssertEqual(graded.startMs,1000);XCTAssertEqual(graded.endMs,4000)
    }
    func testStarDeleteAndNormalizationDoNotDestroyHistory() throws {
        let store=try UserStore(url:path())
        try store.saveVocabulary(entry("Chaotic"));try store.saveVocabulary(entry("chaotic"))
        let word=try XCTUnwrap(store.vocabularyRecords().first)
        XCTAssertEqual(try store.vocabularyRecords().count,1)
        try store.setStarred(id:word.id,value:true)
        XCTAssertTrue(try store.vocabularyRecords()[0].starred)
        try store.gradeVocabulary(id:word.id,rating:.again)
        XCTAssertEqual(try store.counts().due,0)
        try store.deleteVocabulary(id:word.id)
        XCTAssertEqual(try store.counts().words,0);XCTAssertEqual(try store.reviewSummary().words,1)
    }
    func testSummaryUsesLocalCalendarDayAndRelearningBecomesDue() throws {
        let store=try UserStore(url:path());try store.saveVocabulary(entry("test"))
        let word=try XCTUnwrap(store.vocabularyRecords().first),now=Date()
        let result=try store.gradeVocabulary(id:word.id,rating:.again,now:now)
        XCTAssertEqual(try store.counts(now:result.dueAt.addingTimeInterval(1)).due,1)
        var calendar=Calendar(identifier:.gregorian);calendar.timeZone=TimeZone(secondsFromGMT:-4*3600)!
        XCTAssertEqual(try store.reviewSummary(now:now,calendar:calendar).ratings,1)
        XCTAssertEqual(try store.reviewSummary(now:calendar.date(byAdding:.day,value:1,to:now)!,calendar:calendar).ratings,0)
    }
}
