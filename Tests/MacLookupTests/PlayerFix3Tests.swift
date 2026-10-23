import XCTest
import Security
import LingoCore
@testable import LingoVisualQA

final class PlayerFix3Tests: XCTestCase {
    func testFirstReadRequestsAuthorizationOnlyOnceAfterSilentFailure() {
        for failure in [errSecAuthFailed,errSecInteractionNotAllowed,errSecInteractionRequired] {
            let session=MacKeychainReadSession();var calls:[Bool]=[]
            let query:(Bool)->(Data?,OSStatus)={ calls.append($0);return (nil,failure) }
            XCTAssertEqual(session.read(using:query).1,failure)
            XCTAssertEqual(session.read(using:query).1,failure)
            XCTAssertEqual(calls,[false,true,false])
        }
    }
    func testAuthorizedReadsAndMissingItemsNeverRequestUI() {
        for status in [errSecSuccess,errSecItemNotFound,errSecNotAvailable] {
            let session=MacKeychainReadSession();var calls:[Bool]=[]
            let payload=Data("fixture".utf8)
            let query:(Bool)->(Data?,OSStatus)={ calls.append($0);return (payload,status) }
            XCTAssertEqual(session.read(using:query).0,payload)
            XCTAssertEqual(session.read(using:query).1,status)
            XCTAssertEqual(calls,[false,false])
        }
        let session=MacKeychainReadSession();var calls:[Bool]=[]
        XCTAssertEqual(session.read { calls.append($0);return $0 ? (Data(),errSecSuccess) : (nil,errSecAuthFailed) }.1,errSecSuccess)
        XCTAssertEqual(session.read { calls.append($0);return (Data(),errSecSuccess) }.1,errSecSuccess)
        XCTAssertEqual(calls,[false,true,false])
    }
    @MainActor func testBothPlayersReturnToOriginalRouteAndKeepPageState() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        let model=AppModel(dataDirectory:root,lookup:WordLookupModel(loadSecrets:{ServiceSecrets()}))
        for origin in [Route.home,.library,.podcasts,.vocabulary] {
            for kind in [LibraryItem.Kind.video,.audio] {
                model.route=origin
                let item=ContentItem(id:UUID().uuidString,title:"Return fixture",kind:kind,source:.local,addedAt:"",mediaKey:"")
                model.openContent(item)
                XCTAssertEqual(model.playerOrigin,origin)
                model.openContent(item) // Opening inside the player must not replace its origin.
                model.returnFromPlayer()
                XCTAssertEqual(model.route,origin)
                XCTAssertEqual(model.selectedMedia?.id,item.id)
                XCTAssertFalse(model.playback.clock.playing)
                XCTAssertNil(model.lookup.anchor)
            }
        }
    }
    @MainActor func testCollapsedWidthAndPlayerUseSystemVolumeWithoutAttenuation() {
        XCTAssertEqual(LingoLayout.sidebarCompact,70)
        let player=PlaybackCoordinator();defer { player.unload() }
        XCTAssertEqual(player.player.volume,1)
        XCTAssertFalse(player.player.isMuted)
    }
}
