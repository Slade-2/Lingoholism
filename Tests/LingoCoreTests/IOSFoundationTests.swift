import XCTest
import AVFoundation
@testable import LingoCore

final class IOSFoundationTests: XCTestCase {
    func directory() throws -> URL {
        let url=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:url,withIntermediateDirectories:true)
        addTeardownBlock { try? FileManager.default.removeItem(at:url) };return url
    }
    func index(_ name: String = "fixture") throws -> LibraryIndex {
        try LibraryIndex.decode(Data("""
        {"version":1,"updated_at":"2026-10-17T10:00:00Z","items":[{"id":"\(name)","title":"Test-only fixture","type":"audio","media_key":"test/audio.mp3","cover_key":"test/cover.jpg","size_bytes":32,"added_at":"2026-10-17T09:00:00Z"}]}
        """.utf8))
    }
    @MainActor func repository(_ root: URL,configuration: R2Configuration = R2Configuration(endpoint:"https://test.invalid",bucket:"media")) throws -> ContentRepository {
        try ContentRepository(store:UserStore(url:root.appendingPathComponent("user.sqlite")),cache:IndexCache(directory:root.appendingPathComponent("cache")),files:ManagedMediaFiles(directory:root.appendingPathComponent("media")),configuration:configuration)
    }
    func wave(_ url: URL) throws {
        // A real, short PCM file for AVFoundation. Test fixture only, never an App resource.
        var data=Data()
        func text(_ value: String) { data.append(contentsOf:value.utf8) }
        func number<T: FixedWidthInteger>(_ value: T) { var le=value.littleEndian;withUnsafeBytes(of:&le) { data.append(contentsOf:$0) } }
        let samples=8000,bytes=samples*2
        text("RIFF");number(UInt32(36+bytes));text("WAVEfmt ");number(UInt32(16));number(UInt16(1));number(UInt16(1));number(UInt32(8000));number(UInt32(16000));number(UInt16(2));number(UInt16(16));text("data");number(UInt32(bytes));data.append(Data(count:bytes))
        try data.write(to:url)
    }
    func testPairingIsCaseInsensitiveExactStemAndSameDirectory() throws {
        let dir=try directory(),media=dir.appendingPathComponent("Lesson.MP4")
        let en=dir.appendingPathComponent("lesson.EN.SRT"),zh=dir.appendingPathComponent("Lesson.zh.srt")
        let wrong=dir.appendingPathComponent("sub/Lesson.en.srt")
        XCTAssertEqual(LocalMediaFiles.kind(for:media),.video)
        XCTAssertEqual(LocalMediaFiles.companion(media:media,suffix:".en.srt",candidates:[wrong,zh,en]),en)
        XCTAssertEqual(LocalMediaFiles.companion(media:media,suffix:".zh.srt",candidates:[wrong,zh,en]),zh)
        XCTAssertNil(LocalMediaFiles.companion(media:media,suffix:".en.srt",candidates:[wrong]))
    }
    func testPlainSRTNeverBecomesEitherLanguage() throws {
        let dir=try directory(),media=dir.appendingPathComponent("Lesson.mp3")
        let plain=dir.appendingPathComponent("Lesson.srt"),en=dir.appendingPathComponent("Lesson.en.srt")
        XCTAssertNil(LocalMediaFiles.companion(media:media,suffix:".en.srt",candidates:[plain]))
        XCTAssertNil(LocalMediaFiles.companion(media:media,suffix:".zh.srt",candidates:[plain,en]))
        XCTAssertNil(LocalMediaFiles.kind(for:dir.appendingPathComponent("Lesson.mkv")))
    }
    @MainActor func testIOSRepositoryOfflineFallsBackToSameSourceAndMarksStale() async throws {
        let root=try directory(),repo=try repository(root),entry=try index()
        try repo.cache.save(entry,identity:IndexCache.identity(repo.configuration))
        try await repo.refresh(loadSecrets:{ ServiceSecrets() },fetch:{ _ in throw URLError(.notConnectedToInternet) })
        XCTAssertTrue(repo.stale);XCTAssertEqual(repo.items.count,1);XCTAssertNotNil(repo.errorMessage)
        XCTAssertEqual(repo.items.first?.id,ContentCatalog.remoteID("fixture",configuration:repo.configuration))
        XCTAssertNil(repo.items.first?.difficulty);XCTAssertNil(repo.items.first?.category)
    }
    @MainActor func testIOSColdStartCacheAppearsBeforeKeychainAndSurvivesKeychainFailure() async throws {
        let root=try directory(),repo=try repository(root),configuration=repo.configuration
        try repo.cache.save(index(),identity:IndexCache.identity(configuration))
        try repo.configure(configuration)
        XCTAssertEqual(repo.items.count,1);XCTAssertTrue(repo.stale)
        var fetched=false
        try await repo.refresh(loadSecrets:{ throw LingoError.message("test keychain unavailable") },fetch:{ _ in fetched=true;return try self.index() })
        XCTAssertFalse(fetched);XCTAssertTrue(repo.stale);XCTAssertEqual(repo.items.count,1)
    }
    @MainActor func testIOSChangingSourceNeverUsesPreviousCache() async throws {
        let repo=try repository(directory())
        try repo.cache.save(index(),identity:IndexCache.identity(repo.configuration));try repo.configure(repo.configuration)
        try repo.configure(R2Configuration(endpoint:"https://other.invalid",bucket:"media"))
        XCTAssertTrue(repo.items.isEmpty);XCTAssertFalse(repo.stale)
        do { try await repo.refresh(loadSecrets:{ ServiceSecrets() },fetch:{ _ in throw URLError(.notConnectedToInternet) });XCTFail("Uncached source must fail") } catch {}
        XCTAssertTrue(repo.items.isEmpty)
    }
    @MainActor func testIOSCachedCoverAndFreshIndexWithoutResources() async throws {
        let repo=try repository(directory()),entry=try index(),identity=IndexCache.identity(repo.configuration)
        let cover=repo.cache.resourceURL(identity:identity,id:"fixture",key:"test/cover.jpg",updatedAt:entry.updatedAt)
        try Data([1,2,3]).write(to:cover)
        try repo.cache.save(entry,identity:identity);try repo.configure(repo.configuration)
        XCTAssertEqual(repo.items.first?.coverPath,cover.path)
        let empty=try LibraryIndex.decode(Data(#"{"version":1,"updated_at":"fresh","items":[]}"#.utf8))
        try await repo.refresh(loadSecrets:{ ServiceSecrets() },fetch:{ _ in empty })
        XCTAssertFalse(repo.stale);XCTAssertTrue(repo.items.isEmpty);XCTAssertNil(repo.errorMessage)
    }
    @MainActor func testIOSOldRefreshCannotReplaceNewSource() async throws {
        let repo=try repository(directory())
        var continuation: CheckedContinuation<LibraryIndex,Error>?
        let task=Task { try await repo.refresh(loadSecrets:{ ServiceSecrets() },fetch:{ _ in try await withCheckedThrowingContinuation { continuation=$0 } }) }
        while continuation == nil { await Task.yield() }
        try repo.configure(R2Configuration(endpoint:"https://new.invalid",bucket:"other"))
        continuation?.resume(returning:try index("old"));try await task.value
        XCTAssertTrue(repo.items.isEmpty);XCTAssertNil(repo.fetchedAt)
    }
    @MainActor func testSandboxCopiesMediaAndPairsSubtitlesThenDeletesOnlyCopies() async throws {
        let root=try directory(),source=root.appendingPathComponent("Lesson.wav")
        try wave(source)
        let en=root.appendingPathComponent("lesson.en.srt"),zh=root.appendingPathComponent("Lesson.zh.srt"),plain=root.appendingPathComponent("Lesson.srt")
        let subtitles=Data("1\n00:00:00,000 --> 00:00:01,000\nTest fixture\n".utf8)
        for url in [en,zh,plain] { try subtitles.write(to:url) }
        let repo=try repository(root)
        try await repo.importMedia(source,selected:[source,en,zh,plain])
        let item=try XCTUnwrap(repo.items.first),url=try repo.files.mediaURL(item)
        XCTAssertNotNil(UUID(uuidString:item.id));XCTAssertEqual(item.englishKey,en.lastPathComponent);XCTAssertEqual(item.chineseKey,zh.lastPathComponent)
        XCTAssertEqual(try Data(contentsOf:url),try Data(contentsOf:source));XCTAssertNotEqual(url,source)
        XCTAssertFalse(FileManager.default.fileExists(atPath:try repo.files.file(id:item.id,name:plain.lastPathComponent).path))
        XCTAssertNil(item.lastPlayed);XCTAssertEqual(try repo.store.dailySeconds(),[:])
        let reopened=try repository(root);XCTAssertEqual(reopened.items.first?.managedFilename,source.lastPathComponent)
        XCTAssertFalse(try XCTUnwrap(reopened.items.first).missing)
        try repo.remove(item)
        XCTAssertTrue(repo.items.isEmpty);XCTAssertFalse(FileManager.default.fileExists(atPath:url.path))
        for original in [source,en,zh,plain] { XCTAssertTrue(FileManager.default.fileExists(atPath:original.path)) }
    }
    @MainActor func testSandboxInvalidCodecRollsBackFilesAndRecord() async throws {
        let root=try directory(),repo=try repository(root),bad=root.appendingPathComponent("broken.mp4")
        try Data("not a video".utf8).write(to:bad)
        do { try await repo.importMedia(bad,selected:[bad]);XCTFail("Invalid media must fail") } catch {}
        XCTAssertTrue(repo.items.isEmpty);XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath:repo.files.directory.path).isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath:bad.path))
    }
    @MainActor func testSandboxDeleteDatabaseFailureRestoresFiles() async throws {
        let root=try directory(),repo=try repository(root),source=root.appendingPathComponent("Lesson.wav")
        try wave(source);try await repo.importMedia(source,selected:[source])
        let item=try XCTUnwrap(repo.items.first),copied=try repo.files.mediaURL(item)
        let database=try SQLiteDatabase(url:root.appendingPathComponent("user.sqlite"))
        try database.execute("CREATE TRIGGER fail_delete BEFORE DELETE ON local_media BEGIN SELECT RAISE(ABORT,'test fixture failure'); END")
        XCTAssertThrowsError(try repo.remove(item))
        XCTAssertTrue(FileManager.default.fileExists(atPath:copied.path));XCTAssertEqual(try repo.store.localContent().count,1)
    }
    @MainActor func testSandboxDatabaseWriteFailureRollsBackRecordAndDiscardsFiles() async throws {
        let root=try directory(),repo=try repository(root),source=root.appendingPathComponent("Lesson.wav")
        try wave(source)
        let database=try SQLiteDatabase(url:root.appendingPathComponent("user.sqlite"))
        try database.execute("CREATE TRIGGER fail_duration BEFORE INSERT ON playback_progress BEGIN SELECT RAISE(ABORT,'test fixture failure'); END")
        do { try await repo.importMedia(source,selected:[source]);XCTFail("Persistence failure must fail import") } catch {}
        XCTAssertTrue(try repo.store.localContent().isEmpty)
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath:repo.files.directory.path).isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath:source.path))
    }
    func testSandboxPathsRejectTraversalAndRemoteDeletion() throws {
        let root=try directory(),files=try ManagedMediaFiles(directory:root),id=UUID().uuidString
        for name in ["../outside","/tmp/outside","..","a/b","a\\b",""] { XCTAssertThrowsError(try files.file(id:id,name:name)) }
        XCTAssertThrowsError(try files.folder(id:"../outside"))
        let remote=ContentItem.remote(try index().items[0])
        XCTAssertThrowsError(try files.remove(remote,store:UserStore(url:root.appendingPathComponent("user.sqlite"))))
    }
    @MainActor func testSchema3MigrationPreservesMacBookmarksAndAddsManagedFilename() throws {
        let root=try directory(),url=root.appendingPathComponent("user.sqlite"),store=try UserStore(url:url)
        let bookmark=Data([1,2,3]),id=UUID().uuidString
        let item=ContentItem(id:id,title:"Mac reference",kind:.video,source:.local,addedAt:"2026-10-17T00:00:00Z",mediaKey:"",bookmark:bookmark)
        try store.saveLocal(item)
        let database=try SQLiteDatabase(url:url)
        try database.execute("ALTER TABLE local_media DROP COLUMN managed_filename");try database.execute("PRAGMA user_version=3")
        let migrated=try UserStore(url:url)
        XCTAssertEqual(try migrated.localContent().first?.bookmark,bookmark);XCTAssertNil(try migrated.localContent().first?.managedFilename)
        XCTAssertEqual(try database.rows("PRAGMA user_version").first?["user_version"],"4")
    }
    @MainActor func testLearnUsesRealHistoryAndMetadataDurationIsNotPlayback() throws {
        let repo=try repository(directory())
        let a=ContentItem(id:UUID().uuidString,title:"A",kind:.audio,source:.local,addedAt:"2026-10-17T00:00:00Z",mediaKey:"")
        var b=a;b.id=UUID().uuidString
        try repo.store.setDuration(mediaID:a.id,milliseconds:10000)
        XCTAssertNil(ContentCatalog.recent(try repo.store.decorate([a,b])))
        try repo.store.savePlayback(mediaID:a.id,positionMs:4000,durationMs:10000,completed:false,seconds:0,now:Date(timeIntervalSince1970:10))
        try repo.store.savePlayback(mediaID:b.id,positionMs:7000,durationMs:10000,completed:false,seconds:0,now:Date(timeIntervalSince1970:20))
        let recent=ContentCatalog.recent(try repo.store.decorate([b,a]))
        XCTAssertEqual(recent?.id,b.id);XCTAssertEqual(recent?.positionMs,7000)
    }
}
