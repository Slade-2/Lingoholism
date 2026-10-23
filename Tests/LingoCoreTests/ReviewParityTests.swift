import XCTest
@testable import LingoCore

/// The identical isolated seed and expectations execute natively on macOS and iOS.
@MainActor final class ReviewParityTests: XCTestCase {
    func testSameSeedQueueFourGradesAndHandCalculatedStatistics() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:root) }
        let url=root.appendingPathComponent("user.sqlite"),store=try UserStore(url:url),db=try SQLiteDatabase(url:url)
        let formatter=ISO8601DateFormatter(),now=formatter.date(from:"2026-10-22T12:00:00Z")!
        let names=["alpha","bravo","charlie","delta","future"]
        let ids=(1...5).map { String(format:"00000000-0000-0000-0000-%012d",$0) }
        for i in (0..<5).reversed() {
            let name=names[i]
            try store.saveVocabulary(VocabularyEntry(lemma:name,displayForm:name,definition:nil,explanation:nil,sentenceEN:"",sentenceZH:"",mediaID:nil,cueID:nil,startMs:nil,endMs:nil))
            let offset=[-120.0,-60,0,0,86400][i]
            try db.execute("UPDATE vocabulary SET id=?,due_at=?,interval_seconds=?,ease=?,repetitions=?,lapses=? WHERE lemma=?",[ids[i],formatter.string(from:now.addingTimeInterval(offset)),i == 1 ? "172800":"0",i == 1 ? "2.2":"2.5",i == 1 ? "3":"0",i == 1 ? "1":"0",name])
        }
        var calendar=Calendar(identifier:.iso8601);calendar.timeZone=TimeZone(secondsFromGMT:0)!
        try db.execute("UPDATE vocabulary SET created_at=?,updated_at=?",[formatter.string(from:now),formatter.string(from:now)])
        let seed=try db.rows("SELECT id,lemma,due_at,interval_seconds,ease,repetitions,lapses FROM vocabulary ORDER BY id")
        let state=ReviewSessionState();state.start(records:try store.vocabularyRecords(),now:now,calendar:calendar)
        XCTAssertEqual(state.queue.map(\.id),Array(ids.prefix(4)))
        XCTAssertEqual(try store.counts(now:now).due,4)
        XCTAssertFalse(state.grade(.good,store:store,now:now));XCTAssertEqual(state.finished,0)
        let expected=[60.0,207360,86400,216000]
        var grades: [[String:Any]]=[]
        for (index,rating) in ReviewRating.allCases.enumerated() {
            let previous=try XCTUnwrap(state.current),expectedState=SRSScheduler().nextState(previous.review,rating:rating)
            state.revealed=true;XCTAssertTrue(state.grade(rating,store:store,now:now));XCTAssertFalse(state.revealed)
            let record=try XCTUnwrap(store.vocabularyRecords().first{$0.id == ids[index]})
            XCTAssertEqual(record.review,expectedState);XCTAssertEqual(record.review.interval,expected[index]);XCTAssertEqual(record.dueAt,now.addingTimeInterval(expected[index]))
            grades.append(["id":record.id,"rating":rating.rawValue,"due":formatter.string(from:record.dueAt),"interval":record.review.interval,"ease":record.review.ease,"repetitions":record.review.repetitions,"lapses":record.review.lapses])
        }
        XCTAssertEqual(state.finished,4);XCTAssertNil(state.current)
        XCTAssertEqual(try store.reviewSummary(now:now,calendar:calendar).ratings,4)
        XCTAssertEqual(try store.counts(now:now).due,0)
        let daily=["2026-10-18":600.0,"2026-10-19":120,"2026-10-20":180,"2026-10-21":60,"2026-10-22":240]
        for (index,day) in daily.keys.sorted().enumerated() {
            try db.execute("INSERT INTO playback_daily (id,created_at,updated_at,media_id,day,seconds) VALUES (?,?,?,?,?,?)",[String(format:"00000000-0000-0000-0001-%012d",index),formatter.string(from:now),formatter.string(from:now),"fixture-media",day,String(daily[day]!)])
        }
        let stats=LearningStatistics(daily:try store.dailySeconds(),now:now,calendar:calendar)
        XCTAssertEqual(stats.todaySeconds,240);XCTAssertEqual(stats.weekSeconds,600);XCTAssertEqual(stats.streak,5)
        let output: [String:Any]=["seedVersion":1,"seed":seed,"dailySeed":daily,"now":formatter.string(from:now),"queue":Array(ids.prefix(4)),"grades":grades,"statistics":["todaySeconds":stats.todaySeconds,"weekSeconds":stats.weekSeconds,"streak":stats.streak]]
        let data=try JSONSerialization.data(withJSONObject:output,options:[.sortedKeys,.prettyPrinted])
        #if os(iOS)
        let attachment=XCTAttachment(data:data,uniformTypeIdentifier:"public.json");attachment.name="I3-review-parity";attachment.lifetime = .keepAlways;add(attachment)
        #else
        if let path=ProcessInfo.processInfo.environment["LINGO_PARITY_OUTPUT"] { try data.write(to:URL(fileURLWithPath:path)) }
        #endif
    }
    func testSessionPreservesRevealedCardAndFailedGradeDoesNotAdvance() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        let store=try UserStore(url:root.appendingPathComponent("user.sqlite"))
        try store.saveVocabulary(VocabularyEntry(lemma:"test",displayForm:"test",definition:nil,explanation:nil,sentenceEN:"",sentenceZH:"",mediaID:nil,cueID:nil,startMs:nil,endMs:nil))
        let state=ReviewSessionState();state.start(records:try store.vocabularyRecords());state.revealed=true
        let current=state.current?.id;state.start(records:try store.vocabularyRecords());XCTAssertTrue(state.revealed);XCTAssertEqual(state.current?.id,current)
        try store.deleteVocabulary(id:current!);XCTAssertFalse(state.grade(.good,store:store));XCTAssertEqual(state.finished,0);XCTAssertEqual(state.current?.id,current);XCTAssertNotNil(state.error)
        state.start(records:try store.vocabularyRecords());XCTAssertNil(state.current);XCTAssertFalse(state.revealed)
    }
    func testSQLiteRealRoundTripPreservesEaseWithoutTextConversion() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:root) }
        let db=try SQLiteDatabase(url:root.appendingPathComponent("precision.sqlite")),value=2.2-0.15
        try db.execute("CREATE TABLE precision_probe (value REAL)")
        try db.execute("INSERT INTO precision_probe VALUES (?)",[String(value)])
        let text=try XCTUnwrap(db.rows("SELECT value FROM precision_probe").first?["value"])
        XCTAssertEqual(try XCTUnwrap(Double(text)).bitPattern,value.bitPattern)
    }
}
