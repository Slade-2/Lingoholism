import XCTest
@testable import LingoCore
final class ContentTests: XCTestCase {
    func directory() throws -> URL {
        let url=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:url,withIntermediateDirectories:true)
        addTeardownBlock { try? FileManager.default.removeItem(at:url) };return url
    }
    func item() -> ContentItem { ContentItem(id:UUID().uuidString,title:"Test fixture",kind:.video,source:.local,addedAt:"2026-10-16T00:00:00Z",mediaKey:"",englishKey:"test.en.srt",chineseKey:"test.zh.srt",bookmark:Data([0,1,255]),folderBookmark:Data([5,0,254])) }
    func testBookmarkPersistenceEditingAndRemovalLeavesOriginal() throws {
        let dir=try directory(),url=dir.appendingPathComponent("user.sqlite"),file=dir.appendingPathComponent("original.mp4")
        try Data("test fixture only".utf8).write(to:file)
        let store=try UserStore(url:url);var original=item()
        try store.saveLocal(original)
        try store.saveFolder(bookmark:Data([1,0,255]),pathIdentity:"test-folder")
        XCTAssertEqual(try UserStore(url:url).localContent().first?.bookmark,original.bookmark)
        original.difficulty="中级";original.category="Test";try store.saveLocal(original)
        let loaded=try XCTUnwrap(store.localContent().first)
        XCTAssertEqual(loaded.folderBookmark,original.folderBookmark);XCTAssertEqual(loaded.difficulty,"中级");XCTAssertEqual(loaded.englishKey,"test.en.srt")
        try store.removeLocal(id:original.id);XCTAssertTrue(try store.localContent().isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath:file.path))
        XCTAssertEqual(try UserStore(url:url).folderBookmarks(),[Data([1,0,255])])
    }
    func testCacheIsolationAtomicReplacementAndResourceInvalidation() throws {
        let cache=try IndexCache(directory:directory())
        let a=R2Configuration(endpoint:"https://a.invalid",bucket:"media"),b=R2Configuration(endpoint:"https://b.invalid",bucket:"media")
        let index=try LibraryIndex.decode(Data(#"{"version":1,"updated_at":"v1","items":[]}"#.utf8))
        try cache.save(index,identity:IndexCache.identity(a))
        XCTAssertEqual(try cache.load(identity:IndexCache.identity(a))?.index,index)
        XCTAssertNil(try cache.load(identity:IndexCache.identity(b)))
        let first=cache.resourceURL(identity:"a",id:"x",key:"cover",updatedAt:"v1")
        XCTAssertNotEqual(first,cache.resourceURL(identity:"a",id:"x",key:"cover",updatedAt:"v2"))
        XCTAssertNotEqual(first,cache.resourceURL(identity:"a",id:"x",key:"cover2",updatedAt:"v1"))
        XCTAssertNotEqual(first,cache.resourceURL(identity:"b",id:"x",key:"cover",updatedAt:"v1"))
    }
    func testOfflineFallbackAndNoCrossSourceFallback() async throws {
        let cache=try IndexCache(directory:directory())
        let index=try LibraryIndex.decode(Data(#"{"version":1,"updated_at":"offline-fixture","items":[]}"#.utf8))
        try cache.save(index,identity:"source-a")
        let result=try await cache.refresh(identity:"source-a") { throw LingoError.message("Simulated offline") }
        XCTAssertTrue(result.stale);XCTAssertEqual(result.snapshot.index,index)
        do { _=try await cache.refresh(identity:"source-b") { throw LingoError.message("Simulated offline") };XCTFail("must not use another source's cache") } catch { }
        let fresh=try await cache.refresh(identity:"source-a") { index }
        XCTAssertFalse(fresh.stale)
    }
    func testProgressDecorationAndUnknownMetadataHonesty() throws {
        let dir=try directory(),url=dir.appendingPathComponent("user.sqlite"),store=try UserStore(url:url)
        let original=item();try store.saveLocal(original);try store.setDuration(mediaID:original.id,milliseconds:120000)
        var decorated=try XCTUnwrap(store.decorate([original]).first)
        XCTAssertEqual(decorated.durationMs,120000);XCTAssertNil(decorated.lastPlayed);XCTAssertFalse(decorated.matches("继续学习"))
        XCTAssertEqual(decorated.remainingMs,120000)
        var done=decorated;done.positionMs=120000;XCTAssertFalse(done.matches("继续学习"))
        var dated=original;dated.addedAt="2026-10-16T12:00:00+02:00"
        var utc=original;utc.addedAt="2026-10-16T11:00:00Z";XCTAssertTrue(utc.sortDate>dated.sortDate)
        let db=try SQLiteDatabase(url:url)
        try db.execute("UPDATE playback_progress SET position_ms=60000,last_played_at='2026-10-16T12:00:00Z' WHERE media_id=?",[original.id])
        decorated=try XCTUnwrap(store.decorate([original]).first);XCTAssertEqual(decorated.progress,0.5);XCTAssertTrue(decorated.matches("继续学习"))
        var remote=original;remote.source = .r2;remote.difficulty="初级";XCTAssertFalse(remote.matches("初级"))
        var unknown=item();unknown.durationMs=nil;XCTAssertNil(unknown.remainingMs);XCTAssertNil(unknown.progress)
    }
}
