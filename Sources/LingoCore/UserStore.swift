import Foundation

public final class UserStore {
    private let database: SQLiteDatabase
    public init(url: URL) throws {
        database = try SQLiteDatabase(url: url)
        try database.transaction {
            for sql in Self.schema { try database.execute(sql) }
            try database.execute("PRAGMA user_version = 1")
        }
    }
    public func setting(_ key: String) throws -> String? {
        try database.rows("SELECT value FROM settings WHERE key = ?", [key]).first?["value"]
    }
    public func setSetting(_ key: String, value: String) throws {
        // Only explicit non-secret preferences may enter the user database.
        guard Self.allowedSettings.contains(key) else { throw LingoError.message("此配置不能写入用户数据库。") }
        let now = ISO8601DateFormatter().string(from: Date())
        try database.execute("INSERT INTO settings (id,key,value,created_at,updated_at) VALUES (?,?,?,?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value,updated_at=excluded.updated_at", [UUID().uuidString,key,value,now,now])
    }
    public func counts(now: Date = Date()) throws -> (words: Int, due: Int, media: Int) {
        let date = ISO8601DateFormatter().string(from: now)
        func count(_ sql: String, _ values: [String?] = []) throws -> Int { Int(try database.rows(sql, values).first?["count"] ?? "0") ?? 0 }
        return (try count("SELECT COUNT(*) AS count FROM vocabulary"), try count("SELECT COUNT(*) AS count FROM vocabulary WHERE due_at <= ?", [date]), try count("SELECT COUNT(*) AS count FROM local_media"))
    }
    public func dailySeconds() throws -> [String: Double] {
        let rows = try database.rows("SELECT day,SUM(seconds) AS seconds FROM playback_daily GROUP BY day")
        return Dictionary(uniqueKeysWithValues: rows.compactMap { row in
            guard let day = row["day"], let value = Double(row["seconds"] ?? "") else { return nil }; return (day,value)
        })
    }
    public static let allowedSettings: Set<String> = ["r2.endpoint","r2.bucket","r2.lastSync","r2.status","subtitle.en","subtitle.zh","playback.speed","lookup.pause","transcript.follow","review.reminder"]
    private static let identity = "id TEXT PRIMARY KEY NOT NULL CHECK(length(id)=36), created_at TEXT NOT NULL, updated_at TEXT NOT NULL"
    private static let schema = [
        "CREATE TABLE IF NOT EXISTS local_media (\(identity), title TEXT NOT NULL, type TEXT NOT NULL CHECK(type IN ('video','audio')), bookmark BLOB NOT NULL, folder_bookmark BLOB, subtitle_en_bookmark BLOB, subtitle_zh_bookmark BLOB, cover_path TEXT, duration_ms INTEGER, difficulty TEXT, category TEXT, missing INTEGER NOT NULL DEFAULT 0)",
        "CREATE TABLE IF NOT EXISTS playback_progress (\(identity), media_id TEXT NOT NULL UNIQUE, position_ms INTEGER NOT NULL DEFAULT 0 CHECK(position_ms>=0), duration_ms INTEGER, completed INTEGER NOT NULL DEFAULT 0, last_played_at TEXT)",
        "CREATE TABLE IF NOT EXISTS playback_daily (\(identity), media_id TEXT NOT NULL, day TEXT NOT NULL, seconds REAL NOT NULL CHECK(seconds>=0), UNIQUE(media_id,day))",
        "CREATE TABLE IF NOT EXISTS vocabulary (\(identity), lemma TEXT NOT NULL UNIQUE COLLATE NOCASE, display_form TEXT NOT NULL, phonetic TEXT, part_of_speech TEXT, meaning_zh TEXT, definition_en TEXT, ai_explanation TEXT, sentence_en TEXT, sentence_zh TEXT, source_media_id TEXT, source_cue_id TEXT, sentence_start_ms INTEGER, sentence_end_ms INTEGER, starred INTEGER NOT NULL DEFAULT 0, review_state TEXT NOT NULL DEFAULT 'new', due_at TEXT NOT NULL, interval_seconds REAL NOT NULL DEFAULT 0, ease REAL NOT NULL DEFAULT 2.5, repetitions INTEGER NOT NULL DEFAULT 0, lapses INTEGER NOT NULL DEFAULT 0, last_reviewed_at TEXT)",
        "CREATE TABLE IF NOT EXISTS ai_cache (\(identity), context_hash TEXT NOT NULL UNIQUE, lemma TEXT NOT NULL, sentence TEXT NOT NULL, explanation TEXT NOT NULL, model TEXT NOT NULL)",
        "CREATE TABLE IF NOT EXISTS notes (\(identity), media_id TEXT NOT NULL, time_ms INTEGER NOT NULL CHECK(time_ms>=0), text TEXT NOT NULL)",
        "CREATE TABLE IF NOT EXISTS settings (\(identity), key TEXT NOT NULL UNIQUE, value TEXT NOT NULL)",
        "CREATE INDEX IF NOT EXISTS vocabulary_due ON vocabulary(due_at)",
        "CREATE INDEX IF NOT EXISTS notes_media ON notes(media_id,time_ms)"
    ]
}
