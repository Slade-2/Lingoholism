import SwiftUI
import LingoCore

@MainActor final class ReviewSession: ObservableObject {
    @Published private(set) var queue: [VocabularyRecord]=[]
    @Published private(set) var finished=0
    @Published var revealed=false
    @Published var error: String?
    private var day: Date?
    var current: VocabularyRecord? { queue.first }
    var total: Int { finished+queue.count }
    func start(model: AppModel,restart: Bool=false,now: Date = Date()) {
        let newDay=day != Calendar.current.startOfDay(for:now)
        if restart || newDay || queue.isEmpty {
            model.refreshVocabulary()
            queue=model.vocabulary.filter { $0.dueAt<=now }.sorted { $0.dueAt == $1.dueAt ? $0.id<$1.id : $0.dueAt<$1.dueAt }
            if !queue.isEmpty || restart || newDay { finished=0 }
            day=Calendar.current.startOfDay(for:now);revealed=false;error=nil
        } else {
            let previous=current?.id
            queue=queue.compactMap { old in model.vocabulary.first { $0.id == old.id && $0.dueAt<=now } }
            if current?.id != previous { revealed=false }
        }
    }
    func grade(_ rating: ReviewRating,model: AppModel) {
        guard revealed,let current else { return }
        do {
            guard let store=model.store else { throw LingoError.message("本地数据库不可用，请重试。") }
            try store.gradeVocabulary(id:current.id,rating:rating)
            queue.removeFirst();finished+=1;revealed=false;error=nil;model.refreshVocabulary()
        } catch { self.error=error.localizedDescription }
    }
}
