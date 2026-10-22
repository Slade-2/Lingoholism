import SwiftUI

/// Shared cache-first AI and persistence entry points, also used by the Mac word model.
@MainActor public enum LookupServices {
    public static func explanation(store: UserStore,lemma: String,sentence: String,loadSecrets: () async throws -> ServiceSecrets,request: (String,String,String) async throws -> String) async throws -> (text: String,cached: Bool)? {
        if let text=try store.cachedExplanation(lemma:lemma,sentence:sentence) { return (text,true) }
        let secrets=try await loadSecrets()
        try Task.checkCancellation()
        guard !secrets.deepSeekKey.isEmpty else { return nil }
        let text=try await request(secrets.deepSeekKey,lemma,sentence)
        try Task.checkCancellation()
        try store.cacheExplanation(text,lemma:lemma,sentence:sentence)
        return (text,false)
    }
    public static func save(store: UserStore,lemma: String,displayForm: String,definition: WordDefinition?,explanation: String?,cue: BilingualCue,mediaID: String?) throws {
        try store.saveVocabulary(VocabularyEntry(lemma:lemma,displayForm:displayForm,definition:definition,explanation:explanation,sentenceEN:cue.english,sentenceZH:cue.chinese,mediaID:mediaID,cueID:cue.id,startMs:cue.startMs,endMs:cue.endMs))
    }
}

/// iOS tap/Sheet adapter owns the existing LookupPlaybackSession, without a second pause policy.
@MainActor public final class PlayerLookupSession: ObservableObject {
    public enum AIState: Equatable { case idle,loading,ready(String,cached:Bool),noKey,failed(String) }
    @Published public var presented=false
    @Published public private(set) var loading=false
    @Published public private(set) var definition: WordDefinition?
    @Published public private(set) var cue: BilingualCue?
    @Published public private(set) var displayForm=""
    @Published public private(set) var range=NSRange(location:0,length:0)
    @Published public private(set) var saved=false
    @Published public private(set) var error: String?
    @Published public private(set) var ai: AIState = .idle
    private let playback: PlaybackCoordinator
    private let store: UserStore
    private let worker: DictionaryWorker
    private let secrets: () async throws -> ServiceSecrets
    private let request: (String,String,String) async throws -> String
    private var policy=LookupPlaybackSession()
    private var mediaID: String?
    private var generation=UUID()
    public var lemma: String { definition?.word ?? DictionaryService.normalize(displayForm) }
    public init(playback: PlaybackCoordinator,store: UserStore,worker: DictionaryWorker,loadSecrets: @escaping () async throws -> ServiceSecrets,request: @escaping (String,String,String) async throws -> String = { try await DeepSeekExplainer(apiKey:$0).explain(lemma:$1,sentence:$2) }) {
        self.playback=playback;self.store=store;self.worker=worker;secrets=loadSecrets;self.request=request
    }
    public func select(cue: BilingualCue,offset: Int,pause: Bool) async {
        mediaID=playback.item?.id
        if policy.begin(enabled:pause,mediaID:mediaID,playing:playback.clock.playing,manualRevision:playback.manualPlaybackRevision) { playback.pause() }
        generation=UUID();let revision=generation
        self.cue=cue;displayForm=SubtitleTokenizer.tokens(cue.english).first(where:{$0.id == offset})?.text ?? ""
        range=NSRange(location:offset,length:0);presented=true;loading=true;definition=nil;error=nil;ai = .idle;saved=false
        defer { if generation == revision { loading=false } }
        do {
            let match=try await worker.match(url:nil,sentence:cue.english,offset:offset)
            guard generation == revision else { return }
            definition=match.definition;range=match.range
            if range.length>0 { displayForm=(cue.english as NSString).substring(with:range) }
            saved=try store.vocabulary(lemma:lemma) != nil
        } catch { if generation == revision { self.error="本地词典查询失败，请重试。" } }
    }
    public func close(allowResume: Bool=true) {
        generation=UUID();presented=false;loading=false
        if policy.end(mediaID:playback.item?.id,manualRevision:playback.manualPlaybackRevision,withinPlayer:allowResume && playback.item?.id == mediaID) { playback.play() }
    }
    public func explain() async {
        guard let cue else { return }
        let revision=generation,word=lemma;ai = .loading
        do {
            let result=try await LookupServices.explanation(store:store,lemma:word,sentence:cue.english,loadSecrets:secrets,request:request)
            guard revision == generation else { return }
            if let result { ai = .ready(result.text,cached:result.cached) } else { ai = .noKey }
        } catch { if revision == generation { ai = .failed("语境解释暂不可用，请检查网络与 Key 后重试。") } }
    }
    public func save() {
        guard let cue else { return }
        do {
            let text: String?;if case .ready(let value,_) = ai { text=value } else { text=nil }
            try LookupServices.save(store:store,lemma:lemma,displayForm:displayForm,definition:definition,explanation:text,cue:cue,mediaID:mediaID)
            saved=true;error=nil
        } catch { self.error="生词未保存，请检查磁盘空间后重试。" }
    }
}

/// Interruption recovery respects manual choices and media changes just like lookup recovery.
public struct PlaybackInterruptionSession {
    private var prior: (mediaID: String?,playing: Bool,revision: Int)?
    public init() {}
    public mutating func begin(mediaID: String?,playing: Bool,revision: Int) { prior=(mediaID,playing,revision) }
    public mutating func end(mediaID: String?,revision: Int,shouldResume: Bool) -> Bool {
        defer { prior=nil }
        guard let prior else { return false }
        return shouldResume && prior.playing && prior.mediaID == mediaID && prior.revision == revision
    }
}
