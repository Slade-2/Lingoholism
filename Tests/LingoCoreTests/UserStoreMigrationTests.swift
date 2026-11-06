import XCTest
@testable import LingoCore

final class UserStoreMigrationTests: XCTestCase {
    private func path() throws -> URL {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        addTeardownBlock { try? FileManager.default.removeItem(at:root) }
        return root.appendingPathComponent("user.sqlite")
    }
    func testSchema4DropsNotesAndPreservesEveryOtherTableAndIndex() throws {
        let url=try path(),db=try SQLiteDatabase(url:url)
        // Frozen schema from main 302c3a9, including the schema-4 managed filename column.
        for sql in Self.schema4 { try db.execute(sql) }
        try db.execute("ALTER TABLE local_media ADD COLUMN managed_filename TEXT")
        try db.execute("PRAGMA user_version=4")
        let id=UUID().uuidString,stamp="2026-10-23T12:00:00Z"
        let values=[id,stamp,stamp]
        for (table,columns,extras) in [
            ("local_folders","path_hash,bookmark",["folder","AAECAw=="]),
            ("local_media","title,type,bookmark,folder_bookmark,subtitle_en_bookmark,subtitle_zh_bookmark,cover_path,duration_ms,difficulty,category,managed_filename",["Media","video","AAECAw==","BAUG","media.en.srt","media.zh.srt","cover.jpg","123456","B1","lesson","managed.mp4"]),
            ("playback_progress","media_id,position_ms,duration_ms,completed,last_played_at",[id,"4567","123456","0",stamp]),
            ("playback_daily","media_id,day,seconds",[id,"2026-10-23","12.75"]),
            ("vocabulary","lemma,display_form,meaning_zh,sentence_en,sentence_zh,source_media_id,due_at,interval_seconds,ease,repetitions,lapses",["run","ran","跑","We ran.","我们跑了。",id,stamp,"123.5","2.36","3","1"]),
            ("review_events","vocabulary_id,rating,previous_due_at,next_due_at,interval_seconds",[id,"good",stamp,stamp,"123.5"]),
            ("ai_cache","context_hash,lemma,sentence,explanation,model",["hash","run","We ran.","Fixture explanation","fixture"]),
            ("notes","media_id,time_ms,text",[id,"250","Delete this old note"]),
            ("settings","key,value",["subtitle.en","false"])
        ] {
            let bound=values+extras
            try db.execute("INSERT INTO \(table) (id,created_at,updated_at,\(columns)) VALUES (\(Array(repeating:"?",count:bound.count).joined(separator:",")))",bound)
        }
        try db.execute("UPDATE local_media SET bookmark=X'000102FF00',folder_bookmark=X'FF0080'")
        try db.execute("UPDATE local_folders SET bookmark=X'00FF80'")
        let blobs=try db.rows("SELECT hex(bookmark) AS media,hex(folder_bookmark) AS folder FROM local_media")
        let folderBlobs=try db.rows("SELECT hex(bookmark) AS bookmark FROM local_folders")
        let tables=try db.rows("SELECT name FROM sqlite_master WHERE type='table' ORDER BY name").compactMap { $0["name"] }
        XCTAssertEqual(tables.count,9)
        var before: [String:[[String:String]]]=[:]
        for table in tables where table != "notes" { before[table]=try db.rows("SELECT * FROM \(table) ORDER BY id") }
        let schema=try db.rows("SELECT name,sql FROM sqlite_master WHERE tbl_name != 'notes' ORDER BY name")
        _=try UserStore(url:url)
        XCTAssertEqual(try db.rows("PRAGMA user_version").first?["user_version"],"6")
        XCTAssertEqual(try db.rows("SELECT name FROM sqlite_master WHERE type='table'").count,10)
        XCTAssertTrue(try db.rows("SELECT name FROM sqlite_master WHERE name IN ('notes','notes_media')").isEmpty)
        XCTAssertEqual(try db.rows("SELECT name,sql FROM sqlite_master WHERE name NOT LIKE '%sync_%' ORDER BY name"),schema)
        for (table,rows) in before { XCTAssertEqual(try db.rows("SELECT * FROM \(table) ORDER BY id"),rows,table) }
        XCTAssertThrowsError(try db.rows("SELECT * FROM notes"))
        XCTAssertEqual(try db.rows("SELECT hex(bookmark) AS media,hex(folder_bookmark) AS folder FROM local_media"),blobs)
        XCTAssertEqual(try db.rows("SELECT hex(bookmark) AS bookmark FROM local_folders"),folderBlobs)
        XCTAssertEqual(try db.rows("PRAGMA integrity_check").first?["integrity_check"],"ok")
        _=try UserStore(url:url)
        for (table,rows) in before { XCTAssertEqual(try db.rows("SELECT * FROM \(table) ORDER BY id"),rows,table) }
    }
    func testNewAndReopenedStoreHasExactlyEightTablesWithoutNotes() throws {
        let url=try path()
        _=try UserStore(url:url);_=try UserStore(url:url)
        let db=try SQLiteDatabase(url:url)
        XCTAssertEqual(Set(try db.rows("SELECT name FROM sqlite_master WHERE type='table'").compactMap { $0["name"] }),Set(["local_folders","local_media","playback_progress","playback_daily","vocabulary","review_events","ai_cache","settings","sync_tombstones","sync_conflicts"]))
        XCTAssertEqual(try db.rows("PRAGMA integrity_check").first?["integrity_check"],"ok")
        XCTAssertEqual(try db.rows("PRAGMA user_version").first?["user_version"],"6")
    }
    private static let schema4 = [
            "CREATE TABLE IF NOT EXISTS local_folders (id TEXT PRIMARY KEY NOT NULL CHECK(length(id)=36), created_at TEXT NOT NULL, updated_at TEXT NOT NULL, path_hash TEXT NOT NULL UNIQUE, bookmark BLOB NOT NULL)",
            "CREATE TABLE IF NOT EXISTS local_media (id TEXT PRIMARY KEY NOT NULL CHECK(length(id)=36), created_at TEXT NOT NULL, updated_at TEXT NOT NULL, title TEXT NOT NULL, type TEXT NOT NULL CHECK(type IN ('video','audio')), bookmark BLOB NOT NULL, folder_bookmark BLOB, subtitle_en_bookmark BLOB, subtitle_zh_bookmark BLOB, cover_path TEXT, duration_ms INTEGER, difficulty TEXT, category TEXT, missing INTEGER NOT NULL DEFAULT 0)",
            "CREATE TABLE IF NOT EXISTS playback_progress (id TEXT PRIMARY KEY NOT NULL CHECK(length(id)=36), created_at TEXT NOT NULL, updated_at TEXT NOT NULL, media_id TEXT NOT NULL UNIQUE, position_ms INTEGER NOT NULL DEFAULT 0 CHECK(position_ms>=0), duration_ms INTEGER, completed INTEGER NOT NULL DEFAULT 0, last_played_at TEXT)",
            "CREATE TABLE IF NOT EXISTS playback_daily (id TEXT PRIMARY KEY NOT NULL CHECK(length(id)=36), created_at TEXT NOT NULL, updated_at TEXT NOT NULL, media_id TEXT NOT NULL, day TEXT NOT NULL, seconds REAL NOT NULL CHECK(seconds>=0), UNIQUE(media_id,day))",
            "CREATE TABLE IF NOT EXISTS vocabulary (id TEXT PRIMARY KEY NOT NULL CHECK(length(id)=36), created_at TEXT NOT NULL, updated_at TEXT NOT NULL, lemma TEXT NOT NULL UNIQUE COLLATE NOCASE, display_form TEXT NOT NULL, phonetic TEXT, part_of_speech TEXT, meaning_zh TEXT, definition_en TEXT, ai_explanation TEXT, sentence_en TEXT, sentence_zh TEXT, source_media_id TEXT, source_cue_id TEXT, sentence_start_ms INTEGER, sentence_end_ms INTEGER, starred INTEGER NOT NULL DEFAULT 0, review_state TEXT NOT NULL DEFAULT 'new', due_at TEXT NOT NULL, interval_seconds REAL NOT NULL DEFAULT 0, ease REAL NOT NULL DEFAULT 2.5, repetitions INTEGER NOT NULL DEFAULT 0, lapses INTEGER NOT NULL DEFAULT 0, last_reviewed_at TEXT)",
            "CREATE TABLE IF NOT EXISTS review_events (id TEXT PRIMARY KEY NOT NULL CHECK(length(id)=36), created_at TEXT NOT NULL, updated_at TEXT NOT NULL, vocabulary_id TEXT NOT NULL, rating TEXT NOT NULL, previous_due_at TEXT NOT NULL, next_due_at TEXT NOT NULL, interval_seconds REAL NOT NULL)",
            "CREATE TABLE IF NOT EXISTS ai_cache (id TEXT PRIMARY KEY NOT NULL CHECK(length(id)=36), created_at TEXT NOT NULL, updated_at TEXT NOT NULL, context_hash TEXT NOT NULL UNIQUE, lemma TEXT NOT NULL, sentence TEXT NOT NULL, explanation TEXT NOT NULL, model TEXT NOT NULL)",
            "CREATE TABLE IF NOT EXISTS notes (id TEXT PRIMARY KEY NOT NULL CHECK(length(id)=36), created_at TEXT NOT NULL, updated_at TEXT NOT NULL, media_id TEXT NOT NULL, time_ms INTEGER NOT NULL CHECK(time_ms>=0), text TEXT NOT NULL)",
            "CREATE TABLE IF NOT EXISTS settings (id TEXT PRIMARY KEY NOT NULL CHECK(length(id)=36), created_at TEXT NOT NULL, updated_at TEXT NOT NULL, key TEXT NOT NULL UNIQUE, value TEXT NOT NULL)",
            "CREATE INDEX IF NOT EXISTS vocabulary_due ON vocabulary(due_at)",
            "CREATE INDEX IF NOT EXISTS notes_media ON notes(media_id,time_ms)",
    ]
}
