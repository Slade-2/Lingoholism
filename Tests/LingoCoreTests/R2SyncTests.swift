import XCTest
@testable import LingoCore

@MainActor final class R2SyncTests: XCTestCase {
    private final class MemoryTransport: SyncTransport {
        var objects: [String:Data]=[:]
        var writes: [String]=[]
        var offline=false
        func read(_ key: String) async throws -> Data? {
            if offline { throw URLError(.notConnectedToInternet) }
            return objects[key]
        }
        func write(_ data: Data,to key: String) async throws {
            if offline { throw URLError(.notConnectedToInternet) }
            writes.append(key);objects[key]=data
        }
    }
    private func store() throws -> UserStore {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent("i4-sync-"+UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        addTeardownBlock { try? FileManager.default.removeItem(at:root) }
        return try UserStore(url:root.appendingPathComponent("user.sqlite"))
    }
    private func word(_ lemma: String,store: UserStore,stamp: String="2020-10-29T12:00:00Z",starred: Int=0) throws {
        try store.database.execute("INSERT INTO vocabulary (id,created_at,updated_at,lemma,display_form,due_at,starred) VALUES (?,?,?,?,?,?,?)",[UUID().uuidString,stamp,stamp,lemma,lemma,stamp,String(starred)])
    }
    private func progress(_ media: String,store: UserStore,stamp: String="2026-10-29T12:00:00Z",position: Int) throws {
        try store.database.execute("INSERT INTO playback_progress (id,created_at,updated_at,media_id,position_ms) VALUES (?,?,?,?,?)",[UUID().uuidString,stamp,stamp,media,String(position)])
    }
    func testFirstMergeAndReviewProgressAndScope() async throws {
        let mac=try store(),ios=try store(),wire=MemoryTransport()
        try word("apple",store:mac);try word("banana",store:ios)
        try progress("r2:fixture:clip",store:mac,position:1200)
        try ios.setDuration(mediaID:"r2:fixture:clip",milliseconds:9876)
        try mac.setDuration(mediaID:"r2:fixture:metadata-only",milliseconds:5000)
        try progress("local-file",store:mac,position:999)
        try mac.setSetting("r2.endpoint",value:"https://private.example")
        try mac.database.execute("INSERT INTO ai_cache (id,created_at,updated_at,context_hash,lemma,sentence,explanation,model) VALUES (?,?,?,?,?,?,?,?)",[UUID().uuidString,"2020-01-01T00:00:00Z","2020-01-01T00:00:00Z","private-cache","apple","fixture","private-explanation","fixture"])
        try mac.database.execute("INSERT INTO review_events (id,created_at,updated_at,vocabulary_id,rating,previous_due_at,next_due_at,interval_seconds) VALUES (?,?,?,?,?,?,?,?)",[UUID().uuidString,"2026-10-29T12:00:00Z","2026-10-29T12:00:00Z",try XCTUnwrap(mac.vocabulary(lemma:"apple")?["id"]),"good","2026-10-29T12:00:00Z","2026-10-30T12:00:00Z","86400"])
        let a=try R2SyncEngine(store:mac,transport:wire,device:"mac"),b=try R2SyncEngine(store:ios,transport:wire,device:"ios")
        try await a.synchronize();try await b.synchronize();try await a.synchronize()
        XCTAssertEqual(Set(try mac.vocabularyRecords().map(\.lemma)),["apple","banana"])
        XCTAssertEqual(Set(try ios.vocabularyRecords().map(\.lemma)),["apple","banana"])
        XCTAssertEqual(try ios.syncSnapshot().progress.first?.fields["position_ms"],"1200")
        XCTAssertEqual(try ios.database.rows("SELECT duration_ms FROM playback_progress WHERE media_id='r2:fixture:clip'").first?["duration_ms"],"9876")
        XCTAssertEqual(try ios.syncSnapshot().reviews.count,1)
        XCTAssertEqual(try mac.database.rows("SELECT position_ms FROM playback_progress WHERE media_id='local-file'").first?["position_ms"],"999")
        XCTAssertFalse(try ios.syncSnapshot().progress.contains { $0.key == "local-file" })
        XCTAssertFalse(try ios.syncSnapshot().progress.contains { $0.key == "r2:fixture:metadata-only" })
        XCTAssertEqual(Set(wire.writes),["sync/mac.json","sync/ios.json"])
        XCTAssertEqual(try mac.syncSnapshot(),try ios.syncSnapshot())
        let payload=try XCTUnwrap(wire.objects["sync/mac.json"])
        XCTAssertFalse(String(decoding:payload,as:UTF8.self).contains("private-cache"))
        XCTAssertFalse(String(decoding:payload,as:UTF8.self).contains("private.example"))
    }
    func testConflictWinnerAndAudit() async throws {
        let mac=try store(),ios=try store(),wire=MemoryTransport()
        try word("apple",store:mac,stamp:"2026-10-29T12:00:00Z",starred:0)
        try word("apple",store:ios,stamp:"2026-10-29T12:00:01Z",starred:1)
        try ios.database.execute("UPDATE vocabulary SET review_state='review',due_at='2026-10-30T12:00:00Z' WHERE lemma='apple'")
        let a=try R2SyncEngine(store:mac,transport:wire,device:"mac"),b=try R2SyncEngine(store:ios,transport:wire,device:"ios")
        try await a.synchronize();try await b.synchronize();try await a.synchronize()
        XCTAssertEqual(try mac.vocabulary(lemma:"apple")?["starred"],"1")
        XCTAssertEqual(try mac.vocabulary(lemma:"apple")?["review_state"],"review")
        XCTAssertEqual(try ios.vocabulary(lemma:"apple")?["starred"],"1")
        let audit=try mac.database.rows("SELECT losing_snapshot,winning_snapshot FROM sync_conflicts WHERE record_key='apple'")
        XCTAssertTrue(try audit.contains { row in
            let data=Data((row["losing_snapshot"] ?? "").utf8)
            return try JSONDecoder().decode(SyncRecord.self,from:data).fields["starred"] == "0"
        })
    }
    func testDeletionCannotBeRevivedAndOfflineRetry() async throws {
        let mac=try store(),ios=try store(),wire=MemoryTransport()
        try word("apple",store:mac)
        let a=try R2SyncEngine(store:mac,transport:wire,device:"mac"),b=try R2SyncEngine(store:ios,transport:wire,device:"ios")
        try await a.synchronize();try await b.synchronize()
        let id=try XCTUnwrap(mac.vocabulary(lemma:"apple")?["id"])
        try mac.deleteVocabulary(id:id)
        wire.offline=true
        do { try await a.synchronize();XCTFail("expected offline failure") } catch is URLError {}
        XCTAssertNil(try mac.vocabulary(lemma:"apple"))
        wire.offline=false
        try await a.synchronize();try await b.synchronize();try await a.synchronize()
        XCTAssertNil(try ios.vocabulary(lemma:"apple"))
        XCTAssertNil(try mac.vocabulary(lemma:"apple"))
        XCTAssertTrue(try ios.syncSnapshot().vocabulary.first?.deleted == true)
        try ios.saveVocabulary(VocabularyEntry(lemma:"apple",displayForm:"apple",definition:nil,explanation:nil,sentenceEN:"",sentenceZH:"",mediaID:nil,cueID:nil,startMs:nil,endMs:nil))
        try await b.synchronize();try await a.synchronize()
        XCTAssertNotNil(try mac.vocabulary(lemma:"apple"))
        XCTAssertNotNil(try ios.vocabulary(lemma:"apple"))
    }
    func testSignerRefusesWriteOutsideSync() throws {
        let config=R2Configuration(endpoint:"https://example.r2.cloudflarestorage.com",bucket:"media")
        let secrets=ServiceSecrets(accessKeyID:"fixture",secretAccessKey:"fixture")
        for key in ["library.json","media/movie.mp4","sync/../media/movie.mp4"] {
            XCTAssertThrowsError(try R2Signer.signedSyncPUT(configuration:config,secrets:secrets,key:key))
        }
        XCTAssertNotNil(try R2Signer.signedSyncPUT(configuration:config,secrets:secrets,key:"sync/mac.json"))
    }
    func testMalformedRemoteSnapshotCannotBeReuploaded() async throws {
        let mac=try store(),wire=MemoryTransport(),stamp="2020-10-29T12:00:00Z"
        let poisoned=SyncRecord(key:"apple",updatedAt:stamp,fields:["id":UUID().uuidString,"lemma":"apple","updated_at":stamp,"secretAccessKey":"fixture-secret"])
        wire.objects["sync/ios.json"]=try JSONEncoder().encode(SyncSnapshot(vocabulary:[poisoned],progress:[],reviews:[]))
        let engine=try R2SyncEngine(store:mac,transport:wire,device:"mac")
        do { try await engine.synchronize();XCTFail("expected invalid snapshot rejection") } catch {}
        XCTAssertTrue(wire.writes.isEmpty)
    }
}
