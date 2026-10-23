import XCTest
import LingoCore
@testable import LingoVisualQA

@MainActor final class PlayerPreferenceTests: XCTestCase {
    private func directory() -> URL {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at:root) }
        return root
    }
    func testSubtitleCycleOrderVisibilityAndPersistence() throws {
        let root=directory(),model=AppModel(dataDirectory:root)
        XCTAssertEqual(model.subtitleMode,.bilingual)
        for (mode,en,zh) in [(MacSubtitleMode.english,true,false),(.chinese,false,true),(.off,false,false),(.bilingual,true,true)] {
            model.cycleSubtitles()
            XCTAssertEqual(model.subtitleMode,mode)
            XCTAssertEqual(model.english,en);XCTAssertEqual(model.chinese,zh)
            XCTAssertEqual(AppModel(dataDirectory:root).subtitleMode,mode)
        }
    }
    func testMacModeIgnoresLegacySwitchesAndDoesNotWriteIOSPreferences() throws {
        let root=directory(),model=AppModel(dataDirectory:root)
        let original=["subtitle.en":"false","subtitle.zh":"true","player.subtitle.en":"true","player.subtitle.zh":"false"]
        for (key,value) in original { try model.store?.setSetting(key,value:value) }
        model.reload();XCTAssertEqual(model.subtitleMode,.bilingual)
        model.cycleSubtitles();model.cycleSubtitles();model.reload()
        XCTAssertEqual(model.subtitleMode,.chinese)
        for (key,value) in original { XCTAssertEqual(try model.store?.setting(key),value) }
        try model.store?.setSetting("mac.subtitle.mode",value:"invalid")
        model.reload();XCTAssertEqual(model.subtitleMode,.bilingual)
    }
    func testTranscriptFractionDefaultClampAndReopening() throws {
        let root=directory(),model=AppModel(dataDirectory:root)
        XCTAssertEqual(model.transcriptFraction,1.0/3,accuracy:0.000001)
        for (input,expected) in [(0.1,0.25),(0.4,0.4),(0.9,0.5)] {
            model.setTranscriptFraction(input)
            XCTAssertEqual(model.transcriptFraction,expected)
            XCTAssertEqual(AppModel(dataDirectory:root).transcriptFraction,expected)
        }
        try model.store?.setSetting("mac.transcript.fraction",value:"nan")
        model.reload();XCTAssertEqual(model.transcriptFraction,1.0/3,accuracy:0.000001)
    }
}
