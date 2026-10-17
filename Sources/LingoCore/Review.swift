import Foundation

/// Deterministic, local scheduling. Initial intervals are derived from the ease factor;
/// later intervals grow from the last interval. Again schedules a short relearning step.
public struct SRSScheduler: ReviewScheduling {
    public init() {}
    public func nextState(_ state: ReviewState,rating: ReviewRating) -> ReviewState {
        let ease=max(1.3,min(3.5,state.ease)),day=86400.0
        var next=state
        switch rating {
        case .again:
            next.interval=min(600,60*Double(1+max(0,state.lapses)))
            next.ease=max(1.3,ease-0.2);next.repetitions=0;next.lapses+=1
        case .hard:
            next.interval=state.repetitions == 0 ? day/ease : max(day,state.interval*1.2)
            next.ease=max(1.3,ease-0.15);next.repetitions+=1
        case .good:
            next.interval=state.repetitions == 0 ? day : max(day,state.interval*ease)
            next.ease=ease;next.repetitions+=1
        case .easy:
            next.interval=state.repetitions == 0 ? day*ease : max(day,state.interval*ease*1.3)
            next.ease=min(3.5,ease+0.15);next.repetitions+=1
        }
        next.interval=min(36500*day,next.interval.rounded())
        return next
    }
    public func nextInterval(state: ReviewState,rating: ReviewRating) -> TimeInterval { nextState(state,rating:rating).interval }
}

public struct VocabularyRecord: Identifiable,Equatable {
    public let id: String
    public let lemma,displayForm,phonetic,partOfSpeech,chinese,english: String
    public let explanation,sentenceEN,sentenceZH: String
    public let mediaID,cueID: String?
    public let startMs,endMs: Int?
    public let starred: Bool
    public let createdAt,dueAt: Date
    public let review: ReviewState
    init(row: [String:String]) {
        id=row["id"]!;lemma=row["lemma"] ?? "";displayForm=row["display_form"] ?? lemma
        phonetic=row["phonetic"] ?? "";partOfSpeech=row["part_of_speech"] ?? ""
        chinese=row["meaning_zh"] ?? "";english=row["definition_en"] ?? ""
        explanation=row["ai_explanation"] ?? "";sentenceEN=row["sentence_en"] ?? "";sentenceZH=row["sentence_zh"] ?? ""
        mediaID=row["source_media_id"];cueID=row["source_cue_id"]
        startMs=row["sentence_start_ms"].flatMap(Int.init);endMs=row["sentence_end_ms"].flatMap(Int.init)
        starred=row["starred"] == "1"
        let formatter=ISO8601DateFormatter()
        createdAt=formatter.date(from:row["created_at"] ?? "") ?? .distantPast
        dueAt=formatter.date(from:row["due_at"] ?? "") ?? .distantPast
        review=ReviewState(interval:Double(row["interval_seconds"] ?? "0") ?? 0,ease:Double(row["ease"] ?? "2.5") ?? 2.5,repetitions:Int(row["repetitions"] ?? "0") ?? 0,lapses:Int(row["lapses"] ?? "0") ?? 0)
    }
}

public struct ReviewSummary: Equatable {
    public let ratings,words: Int
}
