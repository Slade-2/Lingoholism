import SwiftUI
import LingoCore

enum Route: String, CaseIterable, Identifiable {
    case home, library, podcasts, video, word, audio, vocabulary, review, settings
    var id: String { rawValue }
    var title: String { switch self {
    case .home: "首页"; case .library: "资料库"; case .podcasts: "播客"; case .video: "视频学习"; case .word: "单词弹窗"; case .audio: "播客播放"; case .vocabulary: "词汇本"; case .review: "复习"; case .settings: "设置"
    } }
    var symbol: String { switch self {
    case .home:"house"; case .library:"rectangle.split.2x1"; case .podcasts:"dot.radiowaves.left.and.right"; case .video:"play.rectangle"; case .word:"text.bubble"; case .audio:"headphones"; case .vocabulary:"book"; case .review:"checkmark.square"; case .settings:"gearshape"
    } }
    static let navigation: [Route] = [.home,.library,.podcasts,.vocabulary,.review,.settings]
}
@MainActor final class AppModel: ObservableObject {
    let playback=PlaybackCoordinator()
    let review=ReviewSession()
    @Published var vocabulary: [VocabularyRecord]=[]
    @Published var selectedVocabularyID: String?
    @Published var vocabularyError: String?
    @Published var replayError: String?
    private var pendingSentence: VocabularyRecord?
    @Published var todayReview: ReviewSummary?
    let lookup: WordLookupModel
    var lookupDictionaryURL: URL? { dictionaryURL }
    @Published var route: Route = .home
    @Published var startupError: String?
    @Published var persistenceError: String?
    @Published var words=0
    @Published var due=0
    @Published var stats=LearningStatistics(daily:[:])
    @Published var endpoint=""
    @Published var bucket="media"
    @Published var english=true
    @Published var chinese=true
    @Published var speed=1.0
    @Published var pauseLookup=true
    @Published var autoFollow=true
    @Published var reminder=true
    @Published var lastSync="尚未同步"
    @Published var r2Status="尚未测试"
    @Published var deepSeekStatus="尚未测试"
    @Published var r2Testing=false
    @Published var deepSeekTesting=false
    @Published var savedAccess=false
    @Published var savedSecret=false
    @Published var savedDeepSeek=false
    @Published var dictionaryVersion="未安装"
    @Published var mediaItems: [ContentItem]=[]
    @Published var contentError: String?
    @Published var contentErrorIsLocal=false
    @Published var contentLoading=false
    @Published var importing=false
    @Published var cachedIndex=false
    @Published var selectedMedia: ContentItem?
    var contentCache: IndexCache?
    var remoteIndex: LibraryIndex?
    var contentStarted=false
    private let dataDirectory: URL?
    private let dictionaryURL: URL?
    private(set) var store: UserStore?
    private(set) var dictionary: DictionaryService?
    private let keychain=KeychainStore()
    init(dataDirectory: URL? = nil, dictionaryURL: URL? = nil,lookup: WordLookupModel? = nil) {
        self.lookup=lookup ?? WordLookupModel()
        self.dataDirectory=dataDirectory
        self.dictionaryURL=dictionaryURL ?? Bundle.main.url(forResource:"ecdict",withExtension:"sqlite")
        reload()
    }
    func reload() {
        startupError=nil
        persistenceError=nil
        do {
            let directory=try dataDirectory ?? FileManager.default.url(for:.applicationSupportDirectory,in:.userDomainMask,appropriateFor:nil,create:true).appendingPathComponent("com.slade2.Lingoholism.v1",isDirectory:true)
            try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
            store=try UserStore(url:directory.appendingPathComponent("user.sqlite"))
            contentCache=try IndexCache(directory:directory.appendingPathComponent("ContentCache"))
            endpoint=try store?.setting("r2.endpoint") ?? ""
            bucket=try store?.setting("r2.bucket") ?? "media"
            english=try store?.setting("subtitle.en") != "false"
            chinese=try store?.setting("subtitle.zh") != "false"
            speed=Double(try store?.setting("playback.speed") ?? "1") ?? 1
            pauseLookup=try store?.setting("lookup.pause") != "false"
            autoFollow=try store?.setting("transcript.follow") != "false"
            reminder=try store?.setting("review.reminder") != "false"
            lastSync=try store?.setting("r2.lastSync") ?? "尚未同步"
            r2Status=try store?.setting("r2.status") ?? "尚未测试"
            refreshVocabulary()
            stats=LearningStatistics(daily:try store!.dailySeconds())
            if let url=dictionaryURL {
                do { dictionary=try DictionaryService(url:url); dictionaryVersion=dictionary!.version }
                catch { dictionary=nil; dictionaryVersion="不可用"; persistenceError="词典暂时无法打开，请重新构建词典。" }
            }
            // QA capture never reads real secrets or user data.
            do { try loadContentCache() }
            catch { remoteIndex=nil;cachedIndex=false;contentError="索引缓存无法读取，请刷新重新获取。" }
            try rebuildContent()
            if dataDirectory == nil && endpoint.isEmpty {
                Task {
                    do {
                        let secrets=try await KeychainReader.load()
                        savedAccess = !secrets.accessKeyID.isEmpty; savedSecret = !secrets.secretAccessKey.isEmpty; savedDeepSeek = !secrets.deepSeekKey.isEmpty
                    } catch { persistenceError="Keychain 暂时无法读取，请在设置中重试。" }
                }
            }
        } catch { startupError=error.localizedDescription }
    }
    func refreshVocabulary() {
        do {
            guard let store else { throw LingoError.message("本地数据库尚未打开。") }
            vocabulary=try store.vocabularyRecords()
            let counts=try store.counts();words=counts.words;due=counts.due
            todayReview=try store.reviewSummary();vocabularyError=nil
        } catch { vocabularyError="词汇记录读取失败，请重试。" }
    }
    func star(_ word: VocabularyRecord) {
        do { try store?.setStarred(id:word.id,value:!word.starred);refreshVocabulary() }
        catch { vocabularyError="星标未保存，请重试。" }
    }
    func deleteWord(_ word: VocabularyRecord) {
        do { try store?.deleteVocabulary(id:word.id);refreshVocabulary();if selectedVocabularyID == word.id { selectedVocabularyID=nil } }
        catch { vocabularyError="词条未删除，请重试。" }
    }
    func canReplay(_ word: VocabularyRecord) -> Bool {
        guard let id=word.mediaID,let start=word.startMs,let end=word.endMs,end>start else { return false }
        return mediaItems.contains { $0.id == id && !$0.missing }
    }
    func replay(_ word: VocabularyRecord) {
        guard canReplay(word),let item=mediaItems.first(where:{$0.id == word.mediaID}) else { replayError="原媒体已移除或无法定位，请在资料库重新定位。";return }
        replayError=nil;pendingSentence=word;openContent(item)
    }
    func replayAfterLoading(_ item: ContentItem) async {
        guard let word=pendingSentence,word.mediaID == item.id else { return }
        pendingSentence=nil
        guard selectedMedia?.id == item.id,[Route.video,.audio].contains(route),let start=word.startMs,let end=word.endMs else { return }
        await playback.playSentence(startMs:start,endMs:end)
    }

    func refreshSecretStatus() throws {
        let secrets=try keychain.load()
        savedAccess = !secrets.accessKeyID.isEmpty
        savedSecret = !secrets.secretAccessKey.isEmpty
        savedDeepSeek = !secrets.deepSeekKey.isEmpty
    }
    func savePreference(_ key: String,_ value: String) {
        do { guard let store else { throw LingoError.message("用户数据库尚未打开。") }; try store.setSetting(key,value:value); persistenceError=nil }
        catch { persistenceError=error.localizedDescription }
    }
    func saveConfiguration(access: String,secret: String,deepSeek: String,clearR2: Bool=false,clearAI: Bool=false) throws {
        if !clearR2 { _=try R2Configuration(endpoint:endpoint,bucket:bucket).validatedEndpoint() }
        var current=try keychain.load()
        if !access.isEmpty { current.accessKeyID=access.trimmingCharacters(in:.whitespacesAndNewlines) }
        if !secret.isEmpty { current.secretAccessKey=secret.trimmingCharacters(in:.whitespacesAndNewlines) }
        if !deepSeek.isEmpty { current.deepSeekKey=deepSeek.trimmingCharacters(in:.whitespacesAndNewlines) }
        if clearR2 { current.accessKeyID=""; current.secretAccessKey="" }
        if clearAI { current.deepSeekKey="" }
        try keychain.save(current)
        guard let store else { throw LingoError.message("用户数据库尚未打开。") }
        if !clearR2 {
            try store.setSetting("r2.endpoint",value:endpoint)
            try store.setSetting("r2.bucket",value:bucket)
            try loadContentCache();try rebuildContent()
        }
        try refreshSecretStatus()
    }
    func saveAI(key: String,clear: Bool=false) throws {
        var current=try keychain.load()
        if clear { current.deepSeekKey="" }
        else if !key.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty { current.deepSeekKey=key.trimmingCharacters(in:.whitespacesAndNewlines) }
        else if current.deepSeekKey.isEmpty { throw LingoError.message("请先输入 DeepSeek API Key，再保存或测试连接。") }
        try keychain.save(current); try refreshSecretStatus()
    }
    func testR2() async {
        r2Testing=true; r2Status="正在读取 library.json…"
        defer { r2Testing=false }
        do {
            let secrets=try keychain.load()
            let index=try await R2Connection(configuration:R2Configuration(endpoint:endpoint,bucket:bucket),secrets:secrets).fetchIndex()
            lastSync=Date.now.formatted(date:.abbreviated,time:.shortened)
            r2Status="连接成功 · \(index.items.count) 个条目（只读测试）"
            savePreference("r2.lastSync",lastSync)
        } catch { r2Status=error.localizedDescription }
        savePreference("r2.status",r2Status)
    }
    func testDeepSeek() async {
        deepSeekTesting=true; deepSeekStatus="正在校验模型访问…"
        defer { deepSeekTesting=false }
        do { let count=try await DeepSeekConnection.test(apiKey:keychain.load().deepSeekKey); deepSeekStatus="连接成功 · \(count) 个模型 · deepseek-flash 可用" }
        catch { deepSeekStatus=error.localizedDescription }
    }
}
