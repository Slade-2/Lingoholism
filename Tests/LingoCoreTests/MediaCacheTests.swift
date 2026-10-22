import XCTest
@testable import LingoCore

final class MediaCacheTests: XCTestCase {
    func cache(limit: Int64=100) throws -> MediaCache {
        let url=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at:url) }
        return try MediaCache(directory:url,limit:limit)
    }
    func fill(_ cache: MediaCache,_ id: String,bytes: Int=30,date: Date=Date()) throws -> MediaCache.Handle {
        let h=try cache.open(mediaID:id,version:"v1",fileExtension:"mp3",now:date)
        try cache.accept(h,status:200,start:0,total:Int64(bytes),etag:"v1",contentType:"audio/mpeg")
        try cache.write(Data(repeating:7,count:bytes),at:0,to:h);return h
    }
    func testKeyStableAcrossSigningAndIsolatesSources() throws {
        let configuration=R2Configuration(endpoint:"https://test.invalid",bucket:"one")
        let id=ContentCatalog.remoteID("same",configuration:configuration)
        let first=MediaCache.key(mediaID:id),second=MediaCache.key(mediaID:ContentCatalog.remoteID("same",configuration:configuration))
        XCTAssertEqual(first,second);XCTAssertEqual(first.count,64)
        XCTAssertNotEqual(first,MediaCache.key(mediaID:ContentCatalog.remoteID("same",configuration:R2Configuration(endpoint:"https://test.invalid",bucket:"two"))))
        XCTAssertFalse(first.contains("https"))
    }
    func testCompleteRequiresExactSizeAndPersistsAcrossReopen() throws {
        let cache=try cache(),h=try cache.open(mediaID:"r2:one",version:"v1",fileExtension:"mp4")
        try cache.accept(h,status:200,start:0,total:10,etag:"one",contentType:"video/mp4")
        try cache.write(Data(repeating:1,count:4),at:0,to:h)
        XCTAssertNil(cache.completedURL(h));XCTAssertEqual(cache.received(h),4)
        try cache.write(Data(repeating:2,count:6),at:4,to:h)
        XCTAssertNotNil(cache.completedURL(h));XCTAssertEqual(cache.usage,10)
        let reopened=try MediaCache(directory:cache.directory,limit:100),again=try reopened.open(mediaID:"r2:one",version:"v1",fileExtension:"mp4")
        XCTAssertNotNil(reopened.completedURL(again));XCTAssertEqual(try reopened.read(again,offset:4,count:6),Data(repeating:2,count:6))
    }
    func testPartialResumeAndIgnoredRangeResetWithoutDuplicatingBytes() throws {
        let cache=try cache(),h=try cache.open(mediaID:"a",version:"v1",fileExtension:"mp3")
        try cache.accept(h,status:200,start:0,total:10,etag:"same",contentType:"audio/mpeg")
        try cache.write(Data(repeating:1,count:4),at:0,to:h)
        XCTAssertThrowsError(try cache.accept(h,status:206,start:3,total:10,etag:"same",contentType:nil))
        try cache.accept(h,status:206,start:4,total:10,etag:"same",contentType:nil)
        try cache.write(Data(repeating:2,count:6),at:4,to:h)
        XCTAssertNotNil(cache.completedURL(h))
        try cache.accept(h,status:200,start:0,total:5,etag:"new",contentType:nil)
        XCTAssertEqual(cache.received(h),0);XCTAssertNil(cache.completedURL(h))
        try cache.write(Data(repeating:3,count:5),at:0,to:h)
        XCTAssertEqual(try cache.read(h,offset:0,count:10),Data(repeating:3,count:5))
    }
    func testRandomSeekNeverCreatesSparseFalseCompleteFile() throws {
        let cache=try cache(),h=try cache.open(mediaID:"a",version:"v1",fileExtension:"mp3")
        try cache.accept(h,status:200,start:0,total:100,etag:nil,contentType:nil)
        try cache.write(Data(count:20),at:80,to:h)
        XCTAssertEqual(cache.usage,0);XCTAssertNil(cache.completedURL(h))
    }
    func testLRUUsesLastPlayedAndProtectsActiveMedia() throws {
        let cache=try cache(limit:70)
        let oldest=try fill(cache,"old",date:Date(timeIntervalSince1970:1))
        let active=try fill(cache,"active",date:Date(timeIntervalSince1970:2));cache.pin(active)
        _=try fill(cache,"new",date:Date(timeIntervalSince1970:3))
        XCTAssertNil(cache.state(oldest));XCTAssertNotNil(cache.completedURL(active));XCTAssertEqual(cache.usage,60)
        try cache.setCapacity(10)
        XCTAssertNotNil(cache.completedURL(active));XCTAssertEqual(cache.usage,30)
        cache.unpin(active);XCTAssertEqual(cache.usage,0)
    }
    func testOpeningUpdatesLRUAndChangedVersionInvalidatesFile() throws {
        let cache=try cache(limit:70)
        let first=try fill(cache,"a",date:Date(timeIntervalSince1970:1)),second=try fill(cache,"b",date:Date(timeIntervalSince1970:2))
        _=try cache.open(mediaID:"a",version:"v1",fileExtension:"mp3",now:Date(timeIntervalSince1970:4))
        _=try fill(cache,"c",date:Date(timeIntervalSince1970:3))
        XCTAssertNotNil(cache.completedURL(first));XCTAssertNil(cache.state(second))
        let updated=try cache.open(mediaID:"a",version:"v2",fileExtension:"mp3")
        XCTAssertNil(cache.state(first));XCTAssertEqual(cache.received(updated),0)
    }
    func testClearInvalidatesInflightWritesAndDoesNotTouchIndexCache() throws {
        let cache=try cache(),h=try fill(cache,"a")
        let other=cache.directory.deletingLastPathComponent().appendingPathComponent(UUID().uuidString)
        try Data("subtitle".utf8).write(to:other);defer { try? FileManager.default.removeItem(at:other) }
        try cache.clear();try cache.write(Data(count:20),at:0,to:h)
        XCTAssertEqual(cache.usage,0);XCTAssertNil(cache.completedURL(h))
        XCTAssertEqual(try Data(contentsOf:other),Data("subtitle".utf8))
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath:cache.directory.path).isEmpty)
    }
    func testOversizedMediaStaysPartialWithinCapacity() throws {
        let cache=try cache(limit:10),h=try cache.open(mediaID:"large",version:"v1",fileExtension:"mp3")
        try cache.accept(h,status:200,start:0,total:20,etag:nil,contentType:nil)
        try cache.write(Data(count:10),at:0,to:h);try cache.write(Data(count:10),at:10,to:h)
        XCTAssertEqual(cache.usage,10);XCTAssertNil(cache.completedURL(h))
    }
    @MainActor func testCompletePlaybackBypassesKeychainAndNetwork() async throws {
        let helper=IOSFoundationTests(),root=try helper.directory(),repo=try helper.repository(root),index=try helper.index()
        addTeardownBlock { try? FileManager.default.removeItem(at:root) }
        try repo.cache.save(index,identity:IndexCache.identity(repo.configuration));try repo.configure(repo.configuration)
        let item=try XCTUnwrap(repo.items.first),cache=try cache(),handle=try cache.open(mediaID:item.id,version:item.mediaKey+"|32|"+index.updatedAt,fileExtension:"mp3")
        try cache.accept(handle,status:200,start:0,total:32,etag:nil,contentType:"audio/mpeg");try cache.write(Data(count:32),at:0,to:handle)
        var keyReads=0
        let media=try await repo.playbackMedia(item,mediaCache:cache,loadSecrets:{ keyReads+=1;throw URLError(.notConnectedToInternet) })
        XCTAssertTrue(media.asset.url.isFileURL);XCTAssertEqual(media.asset.url,cache.completedURL(handle));XCTAssertEqual(keyReads,0)
        media.resource?.stop()
    }
    func testCapacityPreferenceSurvivesDatabaseReopen() throws {
        let cache=try cache(),url=cache.directory.appendingPathComponent("user.sqlite")
        let store=try UserStore(url:url)
        try store.setSetting("cache.media.limit",value:String(MediaCache.defaultLimit))
        XCTAssertEqual(try UserStore(url:url).setting("cache.media.limit"),String(MediaCache.defaultLimit))
        XCTAssertThrowsError(try store.setSetting("deepseek.key",value:"never stored"))
    }

    func testStalePlaybackLeaseCannotUnpinReplacementOfSameMedia() throws {
        let cache=try cache(limit:50),old=try fill(cache,"same")
        cache.pin(old)
        let replacement=try cache.open(mediaID:"same",version:"v2",fileExtension:"mp3")
        cache.pin(replacement)
        try cache.accept(replacement,status:200,start:0,total:30,etag:nil,contentType:nil)
        try cache.write(Data(count:30),at:0,to:replacement)
        cache.unpin(old);try cache.setCapacity(10)
        XCTAssertNotNil(cache.completedURL(replacement))
        cache.unpin(replacement);XCTAssertEqual(cache.usage,0)
    }

    func testETagChangeOnPartialResponseRejectsMixedFile() throws {
        let cache=try cache(),h=try cache.open(mediaID:"same",version:"v1",fileExtension:"mp3")
        try cache.accept(h,status:200,start:0,total:10,etag:"old",contentType:nil);try cache.write(Data(count:4),at:0,to:h)
        XCTAssertThrowsError(try cache.accept(h,status:206,start:4,total:10,etag:"new",contentType:nil))
        XCTAssertEqual(cache.received(h),4);XCTAssertNil(cache.completedURL(h))
    }

    func testCachedLengthIsReconciledOnOpenAndEOFReadDoesNotStatOrLoop() throws {
        let cache=try cache(),h=try fill(cache,"a",bytes:30)
        let url=try XCTUnwrap(cache.completedURL(h)),output=try FileHandle(forWritingTo:url)
        try output.truncate(atOffset:0);try output.close()
        // Hot-path size comes from our write ledger, even after external truncation.
        XCTAssertEqual(cache.received(h),30)
        XCTAssertTrue(try cache.read(h,offset:0,count:30).isEmpty)
        _=try cache.open(mediaID:"a",version:"v1",fileExtension:"mp3")
        XCTAssertEqual(cache.received(h),0);XCTAssertEqual(cache.usage,0);XCTAssertNil(cache.completedURL(h))
    }

}
