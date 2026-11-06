import Foundation

public extension UserStore {
    func syncSnapshot() throws -> SyncSnapshot {
        let words=try syncRows("SELECT id,created_at,updated_at,lemma,display_form,phonetic,part_of_speech,meaning_zh,definition_en,sentence_en,sentence_zh,source_media_id,source_cue_id,sentence_start_ms,sentence_end_ms,starred,review_state,due_at,interval_seconds,ease,repetitions,lapses,last_reviewed_at FROM vocabulary") { row in
            var fields=row
            if !(fields["source_media_id"] ?? "").hasPrefix("r2:") {
                fields.removeValue(forKey:"source_media_id");fields.removeValue(forKey:"source_cue_id")
                fields.removeValue(forKey:"sentence_start_ms");fields.removeValue(forKey:"sentence_end_ms")
            }
            return SyncRecord(key:(row["lemma"] ?? "").lowercased(),updatedAt:row["updated_at"] ?? "",fields:fields)
        }
        let tombstones=try syncRows("SELECT lemma,updated_at FROM sync_tombstones") { row in
            SyncRecord(key:(row["lemma"] ?? "").lowercased(),updatedAt:row["updated_at"] ?? "",deleted:true)
        }
        let progress=try syncRows("SELECT id,created_at,updated_at,media_id,position_ms,completed,last_played_at FROM playback_progress WHERE media_id LIKE 'r2:%' AND (last_played_at IS NOT NULL OR position_ms>0 OR completed=1)") { row in
            SyncRecord(key:row["media_id"] ?? "",updatedAt:row["updated_at"] ?? "",fields:row)
        }
        let reviews=try syncRows("SELECT id,created_at,updated_at,vocabulary_id,rating,previous_due_at,next_due_at,interval_seconds FROM review_events") { row in
            SyncRecord(key:row["id"] ?? "",updatedAt:row["updated_at"] ?? "",fields:row)
        }
        return SyncSnapshot(vocabulary:SyncMerge.merge([SyncSnapshot(vocabulary:words+tombstones,progress:[],reviews:[])]).vocabulary,progress:progress,reviews:reviews)
    }

    func applySync(_ winner: SyncSnapshot,against local: SyncSnapshot,remote: [SyncSnapshot]) throws {
        let candidates=[local]+remote
        try database.transaction {
            for (kind,selected,lists) in [("vocabulary",winner.vocabulary,candidates.map(\.vocabulary)),("progress",winner.progress,candidates.map(\.progress)),("reviews",winner.reviews,candidates.map(\.reviews))] {
                for record in selected {
                    for loser in lists.flatMap({$0}).filter({ $0.key == record.key && $0 != record }) {
                        let encoder=JSONEncoder();encoder.outputFormatting=[.sortedKeys]
                        let left=String(data:try encoder.encode(loser),encoding:.utf8) ?? ""
                        let right=String(data:try encoder.encode(record),encoding:.utf8) ?? ""
                        try database.execute("INSERT INTO sync_conflicts (id,recorded_at,kind,record_key,losing_snapshot,winning_snapshot) VALUES (?,?,?,?,?,?)",[UUID().uuidString,SyncStamp.now(),kind,record.key,left,right])
                    }
                }
            }
            let localWords=Dictionary(uniqueKeysWithValues:local.vocabulary.map { ($0.key,$0) })
            for record in winner.vocabulary where localWords[record.key] != record {
                let previous=try database.rows("SELECT ai_explanation FROM vocabulary WHERE lemma=? COLLATE NOCASE",[record.key]).first?["ai_explanation"]
                try database.execute("DELETE FROM vocabulary WHERE lemma=? COLLATE NOCASE",[record.key])
                if record.deleted {
                    try database.execute("INSERT INTO sync_tombstones (lemma,updated_at) VALUES (?,?) ON CONFLICT(lemma) DO UPDATE SET updated_at=excluded.updated_at",[record.key,record.updatedAt])
                } else {
                    try database.execute("DELETE FROM sync_tombstones WHERE lemma=?",[record.key])
                    let columns=Self.syncWordColumns
                    let values=columns.map { record.fields[$0] }+[previous]
                    try database.execute("INSERT INTO vocabulary (\(columns.joined(separator:",")),ai_explanation) VALUES (\(Array(repeating:"?",count:values.count).joined(separator:",")))",values)
                }
            }
            let localProgress=Dictionary(uniqueKeysWithValues:local.progress.map { ($0.key,$0) })
            for record in winner.progress where localProgress[record.key] != record {
                let columns=Self.syncProgressColumns
                try database.execute("INSERT INTO playback_progress (\(columns.joined(separator:","))) VALUES (\(Array(repeating:"?",count:columns.count).joined(separator:","))) ON CONFLICT(media_id) DO UPDATE SET \(columns.filter{$0 != "media_id"}.map{"\($0)=excluded.\($0)"}.joined(separator:","))",columns.map { record.fields[$0] })
            }
            let localReviews=Set(local.reviews.map(\.key))
            for record in winner.reviews where !localReviews.contains(record.key) {
                let columns=Self.syncReviewColumns
                try database.execute("INSERT OR IGNORE INTO review_events (\(columns.joined(separator:","))) VALUES (\(Array(repeating:"?",count:columns.count).joined(separator:",")))",columns.map { record.fields[$0] })
            }
        }
    }
}

extension UserStore {
    static let syncWordColumns=["id","created_at","updated_at","lemma","display_form","phonetic","part_of_speech","meaning_zh","definition_en","sentence_en","sentence_zh","source_media_id","source_cue_id","sentence_start_ms","sentence_end_ms","starred","review_state","due_at","interval_seconds","ease","repetitions","lapses","last_reviewed_at"]
    static let syncProgressColumns=["id","created_at","updated_at","media_id","position_ms","completed","last_played_at"]
    static let syncReviewColumns=["id","created_at","updated_at","vocabulary_id","rating","previous_due_at","next_due_at","interval_seconds"]
    private func syncRows(_ sql: String,make: ([String:String]) -> SyncRecord) throws -> [SyncRecord] { try database.rows(sql).map(make) }
}
