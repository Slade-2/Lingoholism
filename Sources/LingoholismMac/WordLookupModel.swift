import SwiftUI
import AVFoundation
import LingoCore

private actor DictionaryWorker {
    private var service: DictionaryService?
    func match(url: URL?,sentence: String,offset: Int) throws -> LookupMatch {
        guard let url else { throw LingoError.message("词典未安装，请重新构建词典。") }
        if service == nil { service=try DictionaryService(url:url) }
        return try service!.match(sentence:sentence,offset:offset)
    }
}
@MainActor final class WordLookupModel: ObservableObject {
    enum AIState: Equatable { case idle,loading,ready(String,cached:Bool),noKey,offline,failed(String) }
    @Published var anchor: String?
    @Published var loading=false
    @Published var definition: WordDefinition?
    @Published var dictionaryError: String?
    @Published var ai: AIState = .idle
    @Published var cue: BilingualCue?
    @Published var mediaID: String?
    @Published var range=NSRange(location:0,length:0)
    @Published var displayForm=""
    @Published var saved=false
    @Published var saveError: String?
    @Published var showDetails=false
    private let worker=DictionaryWorker()
    private let loadSecrets: () async throws -> ServiceSecrets
    private let requestExplanation: (String,String,String) async throws -> String
    init(loadSecrets: @escaping () async throws -> ServiceSecrets = { try await KeychainReader.load() },requestExplanation: @escaping (String,String,String) async throws -> String = { key,word,sentence in try await DeepSeekExplainer(apiKey:key).explain(lemma:word,sentence:sentence) }) {
        self.loadSecrets=loadSecrets;self.requestExplanation=requestExplanation
    }
    private let speech=AVSpeechSynthesizer()
    private var lookupTask: Task<Void,Never>?
    private var aiTask: Task<Void,Never>?
    private var generation=UUID()
    var lemma: String { definition?.word ?? DictionaryService.normalize(displayForm) }
    var explanation: String? { if case .ready(let text,_) = ai { return text };return nil }
    func close() { anchor=nil }
    func select(anchor: String,cue: BilingualCue,offset: Int,model: AppModel) {
        lookupTask?.cancel();aiTask?.cancel();generation=UUID();let request=generation
        self.anchor=anchor;self.cue=cue;mediaID=model.selectedMedia?.id;range=NSRange(location:offset,length:0)
        displayForm=SubtitleTokenizer.tokens(cue.english).first(where:{$0.id == offset})?.text ?? ""
        loading=true;definition=nil;dictionaryError=nil;ai = .idle;saved=false;saveError=nil
        if model.pauseLookup { model.playback.pause() }
        lookupTask=Task {
            do {
                let match=try await worker.match(url:model.lookupDictionaryURL,sentence:cue.english,offset:offset)
                guard !Task.isCancelled,generation == request else { return }
                definition=match.definition;range=match.range
                if range.length>0 { displayForm=(cue.english as NSString).substring(with:range) }
                saved=try model.store?.vocabulary(lemma:lemma) != nil
            } catch { guard generation == request else { return };dictionaryError="本地词典暂时无法查询，请重试。" }
            guard !Task.isCancelled,generation == request else { return }
            loading=false;explain(model:model)
        }
    }
    func retry(model: AppModel) {
        guard let cue else { return }
        select(anchor:anchor ?? "retry",cue:cue,offset:range.location,model:model)
    }
    func explain(model: AppModel) {
        guard let cue else { return }
        aiTask?.cancel();let request=generation,word=lemma,sentence=cue.english
        ai = .loading
        aiTask=Task {
            do {
                if let cached=try model.store?.cachedExplanation(lemma:word,sentence:sentence) {
                    guard generation == request else { return };ai = .ready(cached,cached:true);return
                }
                let secrets=try await loadSecrets()
                guard !Task.isCancelled,generation == request else { return }
                guard !secrets.deepSeekKey.isEmpty else { ai = .noKey;return }
                let text=try await requestExplanation(secrets.deepSeekKey,word,sentence)
                guard !Task.isCancelled,generation == request else { return }
                try model.store?.cacheExplanation(text,lemma:word,sentence:sentence)
                ai = .ready(text,cached:false)
            } catch {
                guard !Task.isCancelled,generation == request else { return }
                let code=(error as? URLError)?.code
                if code == .notConnectedToInternet || code == .networkConnectionLost || code == .cannotFindHost || code == .cannotConnectToHost { ai = .offline }
                else { ai = .failed(error.localizedDescription) }
            }
        }
    }
    func save(model: AppModel) {
        guard let cue,let store=model.store else { saveError="本地数据库不可用，请重试。";return }
        do {
            try store.saveVocabulary(VocabularyEntry(lemma:lemma,displayForm:displayForm,definition:definition,explanation:explanation,sentenceEN:cue.english,sentenceZH:cue.chinese,mediaID:mediaID,cueID:cue.id,startMs:cue.startMs,endMs:cue.endMs))
            saved=true;saveError=nil;let counts=try store.counts();model.words=counts.words;model.due=counts.due
        } catch { saveError="未能保存生词，请检查磁盘空间后重试。" }
    }
    func speak() {
        speech.stopSpeaking(at:.immediate)
        let utterance=AVSpeechUtterance(string:lemma);utterance.voice=AVSpeechSynthesisVoice(language:"en-US");speech.speak(utterance)
    }
}
