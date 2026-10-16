import XCTest
@testable import LingoCore

final class LookupPlaybackSessionTests: XCTestCase {
    func testPlayingOpenPausesCloseResumesOnlyOnce() {
        var session=LookupPlaybackSession()
        XCTAssertTrue(session.begin(enabled:true,mediaID:"a",playing:true,manualRevision:0))
        XCTAssertTrue(session.end(mediaID:"a",manualRevision:0,withinPlayer:true))
        XCTAssertFalse(session.end(mediaID:"a",manualRevision:0,withinPlayer:true))
    }
    func testPausedOpenAndCloseNeverResumes() {
        var session=LookupPlaybackSession()
        XCTAssertFalse(session.begin(enabled:true,mediaID:"a",playing:false,manualRevision:0))
        XCTAssertFalse(session.end(mediaID:"a",manualRevision:0,withinPlayer:true))
    }
    func testManualPlayAndPauseWinEvenIfStateReturnsToOriginalValue() {
        for originallyPlaying in [true,false] {
            var session=LookupPlaybackSession()
            _=session.begin(enabled:true,mediaID:"a",playing:originallyPlaying,manualRevision:0)
            XCTAssertFalse(session.end(mediaID:"a",manualRevision:1,withinPlayer:true))
            _=session.begin(enabled:true,mediaID:"a",playing:originallyPlaying,manualRevision:2)
            XCTAssertFalse(session.end(mediaID:"a",manualRevision:4,withinPlayer:true))
        }
    }
    func testPageExitOrMediaChangeDiscardsResume() {
        var session=LookupPlaybackSession()
        _=session.begin(enabled:true,mediaID:"a",playing:true,manualRevision:0)
        XCTAssertFalse(session.end(mediaID:"a",manualRevision:0,withinPlayer:false))
        XCTAssertFalse(session.end(mediaID:"a",manualRevision:0,withinPlayer:true))
        _=session.begin(enabled:true,mediaID:"a",playing:true,manualRevision:0)
        XCTAssertFalse(session.end(mediaID:"b",manualRevision:0,withinPlayer:true))
    }
    func testReplacingWordTransfersPauseAndManualChoice() {
        var session=LookupPlaybackSession()
        XCTAssertTrue(session.begin(enabled:true,mediaID:"a",playing:true,manualRevision:0))
        XCTAssertFalse(session.begin(enabled:true,mediaID:"a",playing:false,manualRevision:0))
        XCTAssertTrue(session.end(mediaID:"a",manualRevision:0,withinPlayer:true))
        _=session.begin(enabled:true,mediaID:"a",playing:true,manualRevision:0)
        // The user played, then paused; a later word must inherit that last paused choice.
        XCTAssertFalse(session.begin(enabled:true,mediaID:"a",playing:false,manualRevision:2))
        XCTAssertFalse(session.end(mediaID:"a",manualRevision:2,withinPlayer:true))
    }
    func testDisabledPreferenceDoesNotInterfere() {
        var session=LookupPlaybackSession()
        XCTAssertFalse(session.begin(enabled:false,mediaID:"a",playing:true,manualRevision:0))
        XCTAssertFalse(session.end(mediaID:"a",manualRevision:0,withinPlayer:true))
    }
}
