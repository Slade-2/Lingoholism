import Foundation

public final class UserStore {
    let database: SQLiteDatabase
    public init(url: URL) throws {
        database = try SQLiteDatabase(url: url)
        try database.transaction {
            for sql in Self.schema { try database.execute(sql) }
            let columns=try database.rows("PRAGMA table_info(local_media)")
            if !columns.contains(where: { $0["name"] == "managed_filename" }) {
                try database.execute("ALTER TABLE local_media ADD COLUMN managed_filename TEXT")
            }
            try database.execute("DROP TABLE IF EXISTS notes")
            try database.execute("PRAGMA user_version = 6")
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
    public func folderBookmarks() throws -> [Data] {
        try database.rows("SELECT CAST(bookmark AS TEXT) AS data FROM local_folders").compactMap { $0["data"].flatMap { Data(base64Encoded:$0) } }
    }
    public func saveFolder(bookmark: Data,pathIdentity: String) throws {
        let now=ISO8601DateFormatter().string(from:Date())
        try database.execute("INSERT INTO local_folders (id,created_at,updated_at,path_hash,bookmark) VALUES (?,?,?,?,CAST(? AS BLOB)) ON CONFLICT(path_hash) DO UPDATE SET bookmark=excluded.bookmark,updated_at=excluded.updated_at",[UUID().uuidString,now,now,pathIdentity,bookmark.base64EncodedString()])
    }
    public func localContent() throws -> [ContentItem] {
        try database.rows("SELECT *,CAST(bookmark AS TEXT) AS bookmark_text,CAST(folder_bookmark AS TEXT) AS folder_text FROM local_media").compactMap { row in
            guard let id=row["id"],let kind=LibraryItem.Kind(rawValue:row["type"] ?? "") else { return nil }
            var item=ContentItem(id:id,title:row["title"] ?? "",kind:kind,source:.local,addedAt:row["created_at"] ?? "",mediaKey:"",englishKey:row["subtitle_en_bookmark"],chineseKey:row["subtitle_zh_bookmark"],coverPath:row["cover_path"],durationMs:row["duration_ms"].flatMap(Int.init),difficulty:row["difficulty"],category:row["category"],bookmark:row["bookmark_text"].flatMap { Data(base64Encoded:$0) },folderBookmark:row["folder_text"].flatMap { Data(base64Encoded:$0) })
            item.managedFilename=row["managed_filename"]
            return item
        }
    }
    public func saveLocal(_ item: ContentItem) throws {
        guard item.source == .local,UUID(uuidString:item.id) != nil,let bookmark=item.bookmark ?? (item.managedFilename != nil ? Data() : nil) else { throw LingoError.message("本地媒体记录无效。") }
        let now=ISO8601DateFormatter().string(from:Date())
        try database.transaction {
            try database.execute("INSERT INTO local_media (id,created_at,updated_at,title,type,bookmark,folder_bookmark,subtitle_en_bookmark,subtitle_zh_bookmark,cover_path,duration_ms,difficulty,category) VALUES (?,?,?,?,?,CAST(? AS BLOB),CAST(? AS BLOB),?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET updated_at=excluded.updated_at,title=excluded.title,bookmark=excluded.bookmark,folder_bookmark=excluded.folder_bookmark,subtitle_en_bookmark=excluded.subtitle_en_bookmark,subtitle_zh_bookmark=excluded.subtitle_zh_bookmark,cover_path=excluded.cover_path,duration_ms=excluded.duration_ms,difficulty=excluded.difficulty,category=excluded.category",[item.id,item.addedAt,now,item.title,item.kind.rawValue,bookmark.base64EncodedString(),item.folderBookmark?.base64EncodedString(),item.englishKey,item.chineseKey,item.coverPath,item.durationMs.map(String.init),item.difficulty,item.category])
            try database.execute("UPDATE local_media SET managed_filename=? WHERE id=?",[item.managedFilename,item.id])
            if let duration=item.durationMs { try setDuration(mediaID:item.id,milliseconds:duration) }
        }
    }
    public func removeLocal(id: String) throws {
        try database.transaction {
            try database.execute("DELETE FROM local_media WHERE id=?",[id])
            try database.execute("DELETE FROM playback_progress WHERE media_id=?",[id])
        }
        // Daily learning time and vocabulary source IDs remain as historical learning records.
    }
    public func setDuration(mediaID: String,milliseconds: Int) throws {
        guard milliseconds>0 else { return }
        let now=ISO8601DateFormatter().string(from:Date())
        try database.execute("INSERT INTO playback_progress (id,created_at,updated_at,media_id,duration_ms) VALUES (?,?,?,?,?) ON CONFLICT(media_id) DO UPDATE SET duration_ms=excluded.duration_ms",[UUID().uuidString,now,now,mediaID,String(milliseconds)])
    }
    public func decorate(_ items: [ContentItem],now: Date = Date(),calendar: Calendar = .current) throws -> [ContentItem] {
        let progress=try database.rows("SELECT * FROM playback_progress")
        let start=calendar.dateInterval(of:.weekOfYear,for:now)!.start
        let formatter=DateFormatter();formatter.calendar=calendar;formatter.timeZone=calendar.timeZone;formatter.dateFormat="yyyy-MM-dd"
        let week=try database.rows("SELECT media_id,SUM(seconds) AS seconds FROM playback_daily WHERE day>=? AND day<=? GROUP BY media_id",[formatter.string(from:start),formatter.string(from:now)])
        return items.map { original in
            var item=original
            if let row=progress.first(where: { $0["media_id"] == item.id }) {
                item.positionMs=Int(row["position_ms"] ?? "0") ?? 0;item.completed=row["completed"] == "1";item.lastPlayed=row["last_played_at"]
                if let duration=row["duration_ms"].flatMap(Int.init) { item.durationMs=duration }
            }
            item.weekSeconds=Double(week.first(where: { $0["media_id"] == item.id })?["seconds"] ?? "0") ?? 0
            return item
        }
    }
    public func savePlayback(mediaID: String,positionMs: Int,durationMs: Int,completed: Bool,seconds: Double,now: Date = Date()) throws {
        let stamp=ISO8601DateFormatter().string(from:now)
        let formatter=DateFormatter();formatter.locale=Locale(identifier:"en_US_POSIX");formatter.dateFormat="yyyy-MM-dd"
        try database.transaction {
            let previous=try database.rows("SELECT updated_at FROM playback_progress WHERE media_id=?",[mediaID]).first?["updated_at"]
            try database.execute("INSERT INTO playback_progress (id,created_at,updated_at,media_id,position_ms,duration_ms,completed,last_played_at) VALUES (?,?,?,?,?,?,?,?) ON CONFLICT(media_id) DO UPDATE SET position_ms=excluded.position_ms,duration_ms=excluded.duration_ms,completed=excluded.completed,last_played_at=excluded.last_played_at,updated_at=excluded.updated_at",[UUID().uuidString,stamp,SyncStamp.after(previous,now:now),mediaID,String(max(0,positionMs)),durationMs>0 ? String(durationMs) : nil,completed ? "1" : "0",stamp])
            // Split wall-clock listening across midnight rather than assigning it all to the last day.
            var cursor=now.addingTimeInterval(-max(0,seconds))
            while cursor<now {
                let end=min(now,Calendar.current.date(byAdding:.day,value:1,to:Calendar.current.startOfDay(for:cursor))!)
                let day=formatter.string(from:cursor),elapsed=end.timeIntervalSince(cursor)
                try database.execute("INSERT INTO playback_daily (id,created_at,updated_at,media_id,day,seconds) VALUES (?,?,?,?,?,?) ON CONFLICT(media_id,day) DO UPDATE SET seconds=seconds+excluded.seconds,updated_at=excluded.updated_at",[UUID().uuidString,stamp,stamp,mediaID,day,String(elapsed)])
                cursor=end
            }
        }
    }
    public func cachedExplanation(lemma: String,sentence: String) throws -> String? {
        try database.rows("SELECT explanation FROM ai_cache WHERE context_hash=? AND model=?",[ContextCacheKey.make(lemma:lemma,sentence:sentence),DeepSeekConnection.model]).first?["explanation"]
    }
    public func cacheExplanation(_ text: String,lemma: String,sentence: String) throws {
        let now=ISO8601DateFormatter().string(from:Date())
        try database.execute("INSERT INTO ai_cache (id,created_at,updated_at,context_hash,lemma,sentence,explanation,model) VALUES (?,?,?,?,?,?,?,?) ON CONFLICT(context_hash) DO UPDATE SET explanation=excluded.explanation,model=excluded.model,updated_at=excluded.updated_at",[UUID().uuidString,now,now,ContextCacheKey.make(lemma:lemma,sentence:sentence),DictionaryService.normalize(lemma),sentence,text,DeepSeekConnection.model])
    }
    public func vocabulary(lemma: String) throws -> [String:String]? {
        try database.rows("SELECT * FROM vocabulary WHERE lemma=? COLLATE NOCASE",[DictionaryService.normalize(lemma)]).first
    }
    public func saveVocabulary(_ entry: VocabularyEntry) throws {
        guard !entry.lemma.isEmpty else { throw LingoError.message("请先选择一个英文单词。") }
        let now=ISO8601DateFormatter().string(from:Date())
        try database.transaction {
            let tombstone=try database.rows("SELECT updated_at FROM sync_tombstones WHERE lemma=?",[entry.lemma.lowercased()]).first?["updated_at"]
            try database.execute("INSERT INTO vocabulary (id,created_at,updated_at,lemma,display_form,phonetic,part_of_speech,meaning_zh,definition_en,ai_explanation,sentence_en,sentence_zh,source_media_id,source_cue_id,sentence_start_ms,sentence_end_ms,due_at) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?) ON CONFLICT(lemma) DO NOTHING",[UUID().uuidString,now,SyncStamp.after(tombstone),entry.lemma,entry.displayForm,entry.phonetic,entry.partOfSpeech,entry.chinese,entry.english,entry.explanation,entry.sentenceEN,entry.sentenceZH,entry.mediaID,entry.cueID,entry.startMs.map(String.init),entry.endMs.map(String.init),now])
            try database.execute("DELETE FROM sync_tombstones WHERE lemma=?",[entry.lemma.lowercased()])
        }
    }
    public func vocabularyRecords() throws -> [VocabularyRecord] {
        try database.rows("SELECT * FROM vocabulary ORDER BY created_at DESC,id").map(VocabularyRecord.init)
    }
    public func setStarred(id: String,value: Bool) throws {
        let previous=try database.rows("SELECT updated_at FROM vocabulary WHERE id=?",[id]).first?["updated_at"]
        try database.execute("UPDATE vocabulary SET starred=?,updated_at=? WHERE id=?",[value ? "1" : "0",SyncStamp.after(previous),id])
    }
    public func deleteVocabulary(id: String) throws {
        // Review history remains for truthful daily summaries, even after deleting a word.
        try database.transaction {
            if let row=try database.rows("SELECT lemma,updated_at FROM vocabulary WHERE id=?",[id]).first,let lemma=row["lemma"] {
                let stamp=SyncStamp.after(row["updated_at"])
                try database.execute("INSERT INTO sync_tombstones (lemma,updated_at) VALUES (?,?) ON CONFLICT(lemma) DO UPDATE SET updated_at=excluded.updated_at",[lemma.lowercased(),stamp])
            }
            try database.execute("DELETE FROM vocabulary WHERE id=?",[id])
        }
    }
    @discardableResult public func gradeVocabulary(id: String,rating: ReviewRating,now: Date = Date()) throws -> VocabularyRecord {
        var updated: VocabularyRecord?
        try database.transaction {
            guard let row=try database.rows("SELECT * FROM vocabulary WHERE id=?",[id]).first else { throw LingoError.message("词条已删除，请刷新复习队列。") }
            let word=VocabularyRecord(row:row)
            guard word.dueAt<=now else { throw LingoError.message("此词条尚未到期，请刷新复习队列。") }
            let state=SRSScheduler().nextState(word.review,rating:rating),formatter=ISO8601DateFormatter()
            let stamp=formatter.string(from:now),due=formatter.string(from:now.addingTimeInterval(state.interval))
            try database.execute("UPDATE vocabulary SET updated_at=?,review_state=?,due_at=?,interval_seconds=?,ease=?,repetitions=?,lapses=?,last_reviewed_at=? WHERE id=?",[SyncStamp.after(row["updated_at"],now:now),rating == .again ? "relearning" : "review",due,String(state.interval),String(state.ease),String(state.repetitions),String(state.lapses),stamp,id])
            try database.execute("INSERT INTO review_events (id,created_at,updated_at,vocabulary_id,rating,previous_due_at,next_due_at,interval_seconds) VALUES (?,?,?,?,?,?,?,?)",[UUID().uuidString,stamp,stamp,id,rating.rawValue,row["due_at"],due,String(state.interval)])
            updated=try database.rows("SELECT * FROM vocabulary WHERE id=?",[id]).first.map(VocabularyRecord.init)
        }
        return updated!
    }
    public func reviewSummary(now: Date = Date(),calendar: Calendar = .current) throws -> ReviewSummary {
        let start=calendar.startOfDay(for:now),end=calendar.date(byAdding:.day,value:1,to:start)!
        let formatter=ISO8601DateFormatter()
        let row=try database.rows("SELECT COUNT(*) AS ratings,COUNT(DISTINCT vocabulary_id) AS words FROM review_events WHERE created_at>=? AND created_at<?",[formatter.string(from:start),formatter.string(from:end)]).first
        return ReviewSummary(ratings:Int(row?["ratings"] ?? "0") ?? 0,words:Int(row?["words"] ?? "0") ?? 0)
    }
    public static let allowedSettings: Set<String> = ["r2.endpoint","r2.bucket","r2.lastSync","r2.status","subtitle.en","subtitle.zh","player.subtitle.en","player.subtitle.zh","player.subtitle.mode","playback.speed","cache.media.limit","lookup.pause","transcript.follow","review.reminder","mac.subtitle.mode","mac.transcript.fraction"]
    private static let identity = "id TEXT PRIMARY KEY NOT NULL CHECK(length(id)=36), created_at TEXT NOT NULL, updated_at TEXT NOT NULL"
    private static let schema = [
        "CREATE TABLE IF NOT EXISTS local_folders (\(identity), path_hash TEXT NOT NULL UNIQUE, bookmark BLOB NOT NULL)",
        "CREATE TABLE IF NOT EXISTS local_media (\(identity), title TEXT NOT NULL, type TEXT NOT NULL CHECK(type IN ('video','audio')), bookmark BLOB NOT NULL, folder_bookmark BLOB, subtitle_en_bookmark BLOB, subtitle_zh_bookmark BLOB, cover_path TEXT, duration_ms INTEGER, difficulty TEXT, category TEXT, missing INTEGER NOT NULL DEFAULT 0)",
        "CREATE TABLE IF NOT EXISTS playback_progress (\(identity), media_id TEXT NOT NULL UNIQUE, position_ms INTEGER NOT NULL DEFAULT 0 CHECK(position_ms>=0), duration_ms INTEGER, completed INTEGER NOT NULL DEFAULT 0, last_played_at TEXT)",
        "CREATE TABLE IF NOT EXISTS playback_daily (\(identity), media_id TEXT NOT NULL, day TEXT NOT NULL, seconds REAL NOT NULL CHECK(seconds>=0), UNIQUE(media_id,day))",
        "CREATE TABLE IF NOT EXISTS vocabulary (\(identity), lemma TEXT NOT NULL UNIQUE COLLATE NOCASE, display_form TEXT NOT NULL, phonetic TEXT, part_of_speech TEXT, meaning_zh TEXT, definition_en TEXT, ai_explanation TEXT, sentence_en TEXT, sentence_zh TEXT, source_media_id TEXT, source_cue_id TEXT, sentence_start_ms INTEGER, sentence_end_ms INTEGER, starred INTEGER NOT NULL DEFAULT 0, review_state TEXT NOT NULL DEFAULT 'new', due_at TEXT NOT NULL, interval_seconds REAL NOT NULL DEFAULT 0, ease REAL NOT NULL DEFAULT 2.5, repetitions INTEGER NOT NULL DEFAULT 0, lapses INTEGER NOT NULL DEFAULT 0, last_reviewed_at TEXT)",
        "CREATE TABLE IF NOT EXISTS review_events (\(identity), vocabulary_id TEXT NOT NULL, rating TEXT NOT NULL, previous_due_at TEXT NOT NULL, next_due_at TEXT NOT NULL, interval_seconds REAL NOT NULL)",
        "CREATE TABLE IF NOT EXISTS ai_cache (\(identity), context_hash TEXT NOT NULL UNIQUE, lemma TEXT NOT NULL, sentence TEXT NOT NULL, explanation TEXT NOT NULL, model TEXT NOT NULL)",
        "CREATE TABLE IF NOT EXISTS settings (\(identity), key TEXT NOT NULL UNIQUE, value TEXT NOT NULL)",
        "CREATE TABLE IF NOT EXISTS sync_tombstones (lemma TEXT PRIMARY KEY COLLATE NOCASE, updated_at TEXT NOT NULL)",
        "CREATE TABLE IF NOT EXISTS sync_conflicts (id TEXT PRIMARY KEY, recorded_at TEXT NOT NULL, kind TEXT NOT NULL, record_key TEXT NOT NULL, losing_snapshot TEXT NOT NULL, winning_snapshot TEXT NOT NULL)",
        "CREATE INDEX IF NOT EXISTS vocabulary_due ON vocabulary(due_at)"
    ]
}
