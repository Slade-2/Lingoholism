import Foundation
import Combine

/// One queue and commit policy for both platforms. Scheduling remains in UserStore/SRSScheduler.
@MainActor public final class ReviewSessionState: ObservableObject {
    @Published public private(set) var queue: [VocabularyRecord]=[]
    @Published public private(set) var finished=0
    @Published public var revealed=false
    @Published public var error: String?
    private var day: Date?
    private var startedAt: Date?
    private var completedAt: Date?
    public init() {}
    public var current: VocabularyRecord? { queue.first }
    public var total: Int { finished+queue.count }
    public static func due(_ records: [VocabularyRecord],at now: Date) -> [VocabularyRecord] {
        records.filter { $0.dueAt<=now }.sorted { $0.dueAt == $1.dueAt ? $0.id<$1.id : $0.dueAt<$1.dueAt }
    }
    public func start(records: [VocabularyRecord],restart: Bool=false,now: Date=Date(),calendar: Calendar = .current) {
        let newDay=day != calendar.startOfDay(for:now)
        if restart || newDay || queue.isEmpty {
            queue=Self.due(records,at:now)
            if !queue.isEmpty || restart || newDay { finished=0;startedAt=queue.isEmpty ? nil : now;completedAt=nil }
            day=calendar.startOfDay(for:now);revealed=false;error=nil
        } else {
            let previous=current?.id
            queue=queue.compactMap { old in records.first { $0.id == old.id && $0.dueAt<=now } }
            if current?.id != previous { revealed=false }
            if queue.isEmpty { completedAt=now }
        }
    }
    @discardableResult public func grade(_ rating: ReviewRating,store: UserStore,now: Date=Date()) -> Bool {
        guard revealed,let current else { return false }
        do {
            try store.gradeVocabulary(id:current.id,rating:rating,now:now)
            queue.removeFirst();finished+=1;revealed=false;error=nil
            if queue.isEmpty { completedAt=now }
            return true
        } catch { self.error=error.localizedDescription;return false }
    }
    public func elapsed(at now: Date=Date()) -> TimeInterval { startedAt.map { max(0,(completedAt ?? now).timeIntervalSince($0)) } ?? 0 }
}

/// A saved sentence is replayable only while its media and complete interval still exist.
public struct VocabularyPlaybackSource: Equatable {
    public let mediaID: String
    public let startMs,endMs: Int
    public init?(word: VocabularyRecord,items: [ContentItem]) {
        guard let id=word.mediaID,let start=word.startMs,let end=word.endMs,end>start,
              items.contains(where:{$0.id == id && !$0.missing}) else { return nil }
        mediaID=id;startMs=start;endMs=end
    }
}
