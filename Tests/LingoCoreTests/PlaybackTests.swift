import XCTest
@testable import LingoCore
final class PlaybackTests: XCTestCase {
    func testTimelineMissingLanguageAndBoundary() {
        let en=SRTParser.parse("1\n00:00:01,000 --> 00:00:02,000\nHello\n\n2\n00:00:03.000 --> 00:00:04.000\nAgain")
        let zh=SRTParser.parse("1\n00:00:01,100 --> 00:00:01,900\n你好")
        let cues=SubtitleTimeline.merge(english:en,chinese:zh)
        XCTAssertEqual(cues[0].chinese,"你好");XCTAssertEqual(cues[1].chinese,"")
        XCTAssertEqual(SubtitleTimeline.activeIndex(at:1000,in:cues),0)
        XCTAssertNil(SubtitleTimeline.activeIndex(at:2000,in:cues));XCTAssertNil(SubtitleTimeline.activeIndex(at:2500,in:cues))
        XCTAssertEqual(SubtitleTimeline.merge(english:[],chinese:zh)[0].chinese,"你好")
        XCTAssertTrue(SubtitleTimeline.merge(english:[],chinese:[]).isEmpty)
    }
    func testPlaybackAndNotesSurviveReopening() throws {
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:dir) }
        let url=dir.appendingPathComponent("test.sqlite"),id=UUID().uuidString,noteID=UUID().uuidString
        let store=try UserStore(url:url)
        try store.savePlayback(mediaID:id,positionMs:10000,durationMs:120000,completed:false,seconds:3)
        try store.savePlayback(mediaID:id,positionMs:90000,durationMs:120000,completed:false,seconds:2)
        let item=ContentItem(id:id,title:"Fixture",kind:.audio,source:.local,addedAt:"",mediaKey:"")
        let reopened=try UserStore(url:url)
        XCTAssertEqual(try reopened.decorate([item])[0].positionMs,90000)
        XCTAssertEqual(try reopened.dailySeconds().values.reduce(0,+),5,accuracy:0.01)
        try store.saveNote(id:noteID,mediaID:id,timeMs:1000,text:"First")
        try store.saveNote(id:noteID,mediaID:id,timeMs:1000,text:"Edited")
        XCTAssertEqual(try reopened.notes(mediaID:id).first?.text,"Edited")
        try store.deleteNote(id:noteID);XCTAssertTrue(try reopened.notes(mediaID:id).isEmpty)
    }
}
