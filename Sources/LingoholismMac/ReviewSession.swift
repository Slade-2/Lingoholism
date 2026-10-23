import SwiftUI
import LingoCore

typealias ReviewSession=ReviewSessionState

extension ReviewSessionState {
    func start(model: AppModel,restart: Bool=false,now: Date=Date()) {
        model.refreshVocabulary()
        start(records:model.vocabulary,restart:restart,now:now)
    }
    func grade(_ rating: ReviewRating,model: AppModel) {
        guard let store=model.store else { error="本地数据库不可用，请重试。";return }
        if grade(rating,store:store) { model.refreshVocabulary() }
    }
}
