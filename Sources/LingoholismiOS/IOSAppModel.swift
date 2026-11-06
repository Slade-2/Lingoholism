import SwiftUI
import Combine
import OSLog
import LingoCore

enum IOSSubtitleMode: String, CaseIterable {
    case bilingual, english, chinese, off

    init(english: Bool,chinese: Bool) {
        switch (english,chinese) {
        case (true,true): self = .bilingual
        case (true,false): self = .english
        case (false,true): self = .chinese
        case (false,false): self = .off
        }
    }
    var next: Self {
        switch self { case .bilingual: .english;case .english: .chinese;case .chinese: .off;case .off: .bilingual }
    }
    var english: Bool { self == .bilingual || self == .english }
    var chinese: Bool { self == .bilingual || self == .chinese }
    var title: String {
        switch self { case .bilingual: "双语";case .english: "只英";case .chinese: "只中";case .off: "关闭" }
    }
}

@MainActor final class IOSAppModel: ObservableObject {
    @Published var items: [ContentItem]=[]
    @Published var errorMessage: String?
    @Published var contentMessage: String?
    @Published var loading=false
    @Published var importing=false
    @Published var stale=false
    @Published var fetchedAt: Date?
    @Published var endpoint=""
    @Published var bucket="media"
    @Published var savedAccess=false
    @Published var savedSecret=false
    var savedR2: Bool { savedAccess && savedSecret }
    @Published var savedAI=false
    @Published var pauseLookup=true { didSet { if preferencesLoaded && pauseLookup != oldValue { preference("lookup.pause",value:String(pauseLookup)) } } }
    @Published var speed=1.0 { didSet { if preferencesLoaded && speed != oldValue { preference("playback.speed",value:String(speed));playback.rate=Float(speed) } } }
    @Published var english=true { didSet { if preferencesLoaded && english != oldValue { preference("subtitle.en",value:String(english)) } } }
    @Published var chinese=true { didSet { if preferencesLoaded && chinese != oldValue { preference("subtitle.zh",value:String(chinese)) } } }
    @Published private(set) var playerSubtitleMode=IOSSubtitleMode.bilingual
    var playerEnglish: Bool { playerSubtitleMode.english }
    var playerChinese: Bool { playerSubtitleMode.chinese }
    @Published var autoFollow=true { didSet { if preferencesLoaded && autoFollow != oldValue { preference("transcript.follow",value:String(autoFollow)) } } }
    @Published var cacheBytes: Int64=0
    @Published var cacheLimit: Int64=MediaCache.defaultLimit
    let playback=PlaybackCoordinator()
    private(set) var mediaCache: MediaCache?
    private(set) var lookup: PlayerLookupSession?
    private var audio: IOSAudioPlayback?
    private var lookupChanges: AnyCancellable?
    private var contentErrorOverride: String?
    @Published var dictionaryVersion="未安装"
    @Published var statistics=LearningStatistics(daily:[:])
    let review=ReviewSessionState()
    @Published var vocabulary: [VocabularyRecord]=[]
    @Published var vocabularyError: String?
    @Published var words=0
    @Published var due=0
    @Published var syncStatus="尚未同步"
    @Published var syncNotice: String?
    @Published var syncing=false
    private let syncLog=Logger(subsystem:"com.slade2.lingoholism.ios.v1",category:"R2Sync")
    private var syncConnectivity: SyncConnectivityMonitor?
    @Published var selectedContentID: String?
    private(set) var repository: ContentRepository?
    private(set) var dictionary: DictionaryWorker?
    private let keychain=KeychainStore(service:"com.slade2.lingoholism.ios.v1")
    private var started=false
    private(set) var startupComplete=false
    private var preferencesLoaded=false
    private let preferenceLog=Logger(subsystem:"com.slade2.lingoholism.ios.v1",category:"PlaybackPreferences")
    var recent: ContentItem? { ContentCatalog.recent(items) }
    var selectedContent: ContentItem? { items.first { $0.id == selectedContentID } }
    init(dataDirectory: URL?=nil,cacheDirectory: URL?=nil) {
        do {
            let root=try dataDirectory ?? FileManager.default.url(for:.applicationSupportDirectory,in:.userDomainMask,appropriateFor:nil,create:true).appendingPathComponent("Lingoholism",isDirectory:true)
            try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
            let store=try UserStore(url:root.appendingPathComponent("user.sqlite"))
            endpoint=try store.setting("r2.endpoint") ?? "";bucket=try store.setting("r2.bucket") ?? "media"
            pauseLookup=try store.setting("lookup.pause") != "false"
            speed=Double(try store.setting("playback.speed") ?? "1") ?? 1
            repository=try ContentRepository(store:store,cache:IndexCache(directory:root.appendingPathComponent("ContentCache")),files:ManagedMediaFiles(directory:root.appendingPathComponent("Media")),configuration:R2Configuration(endpoint:endpoint,bucket:bucket))
            english=try store.setting("subtitle.en") != "false";chinese=try store.setting("subtitle.zh") != "false"
            let playerEnglish=try store.setting("player.subtitle.en").map { $0 != "false" } ?? english
            let playerChinese=try store.setting("player.subtitle.zh").map { $0 != "false" } ?? chinese
            if let stored=try store.setting("player.subtitle.mode") {
                playerSubtitleMode=IOSSubtitleMode(rawValue:stored) ?? .bilingual
            } else {
                playerSubtitleMode=IOSSubtitleMode(english:playerEnglish,chinese:playerChinese)
                try store.setSetting("player.subtitle.mode",value:playerSubtitleMode.rawValue)
            }
            autoFollow=try store.setting("transcript.follow") != "false"
            cacheLimit=Int64(try store.setting("cache.media.limit") ?? "") ?? MediaCache.defaultLimit
            let cacheRoot=try cacheDirectory ?? FileManager.default.url(for:.cachesDirectory,in:.userDomainMask,appropriateFor:nil,create:true).appendingPathComponent("LingoholismMedia",isDirectory:true)
            mediaCache=try MediaCache(directory:cacheRoot,limit:cacheLimit)
            snapshot();preferencesLoaded=true
        } catch { errorMessage="用户数据库无法打开，请重新启动。\(error.localizedDescription)" }
        // A dictionary failure does not block content or settings.
        if let url=Bundle.main.url(forResource:"ecdict",withExtension:"sqlite") { dictionary=DictionaryWorker(url:url);dictionaryVersion="ECDICT · 本机只读词典" }
        else { dictionaryVersion="词典资源缺失，请重新构建 App。" }
        if let repository {
            lookup=PlayerLookupSession(playback:playback,store:repository.store,worker:dictionary ?? DictionaryWorker(),loadSecrets:{ [keychain] in try keychain.load() })
        }
        lookupChanges=lookup?.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
        audio=IOSAudioPlayback(playback:playback)
        logPreferenceState("ready")
    }
    func start() async {
        guard !started else { return };started=true
        do { try refreshKeyStatus() } catch { errorMessage=error.localizedDescription }
        if !endpoint.isEmpty { await refresh() }
        await syncNow()
        syncConnectivity=SyncConnectivityMonitor { [weak self] in Task { await self?.syncNow() } }
        startupComplete=true
    }
    func syncNow() async {
        guard !syncing,let store=repository?.store,!endpoint.isEmpty else { return }
        syncing=true;syncStatus="正在同步学习数据…"
        defer { syncing=false }
        do {
            let secrets=try keychain.load()
            let transport=R2SyncTransport(configuration:R2Configuration(endpoint:endpoint,bucket:bucket),accessKeyID:secrets.accessKeyID,secretAccessKey:secrets.secretAccessKey)
            try await R2SyncEngine(store:store,transport:transport,device:"ios").synchronize()
            snapshot();syncStatus="学习数据同步成功";syncNotice=syncStatus
            syncLog.info("sync succeeded")
        } catch {
            syncStatus="学习数据同步失败：\(error.localizedDescription)";syncNotice=syncStatus
            syncLog.error("sync failed: \(error.localizedDescription,privacy:.public)")
        }
        let notice=syncNotice
        Task { try? await Task.sleep(nanoseconds:4_000_000_000);if syncNotice == notice { syncNotice=nil } }
    }
    func snapshot(contentError: String?=nil) {
        guard let repository else { return }
        if let contentError { contentErrorOverride=contentError }
        else if repository.errorMessage == nil { contentErrorOverride=nil }
        cacheBytes=mediaCache?.usage ?? 0
        items=repository.items;stale=repository.stale;fetchedAt=repository.fetchedAt;contentMessage=contentErrorOverride ?? repository.errorMessage
        do {
            refreshVocabulary()
            statistics=LearningStatistics(daily:try repository.store.dailySeconds())
        } catch { errorMessage=error.localizedDescription }
    }
    func refreshVocabulary(now: Date=Date()) {
        do {
            guard let store=repository?.store else { throw LingoError.message("用户数据库尚未打开。") }
            vocabulary=try store.vocabularyRecords()
            let counts=try store.counts(now:now);words=counts.words;due=counts.due;vocabularyError=nil
        } catch { vocabularyError=error.localizedDescription }
    }
    func startReview(restart: Bool=false,now: Date=Date()) {
        refreshVocabulary(now:now);review.start(records:vocabulary,restart:restart,now:now)
    }
    func grade(_ rating: ReviewRating,now: Date=Date()) {
        guard let store=repository?.store else { review.error="用户数据库尚未打开。";return }
        if review.grade(rating,store:store,now:now) { refreshVocabulary(now:now) }
    }
    func star(_ word: VocabularyRecord) {
        do { try repository?.store.setStarred(id:word.id,value:!word.starred);refreshVocabulary() }
        catch { vocabularyError=error.localizedDescription }
    }
    @discardableResult func deleteWord(_ word: VocabularyRecord) -> Bool {
        do {
            guard let store=repository?.store else { throw LingoError.message("用户数据库尚未打开。") }
            try store.deleteVocabulary(id:word.id);refreshVocabulary();review.start(records:vocabulary);return true
        } catch { vocabularyError=error.localizedDescription;return false }
    }
    func addWord(_ definition: WordDefinition,displayForm: String) throws {
        guard let store=repository?.store else { throw LingoError.message("用户数据库尚未打开。") }
        try store.saveVocabulary(VocabularyEntry(lemma:definition.word,displayForm:displayForm,definition:definition,explanation:nil,sentenceEN:"",sentenceZH:"",mediaID:nil,cueID:nil,startMs:nil,endMs:nil))
        refreshVocabulary()
    }
    func sourceTitle(_ word: VocabularyRecord) -> String {
        guard let id=word.mediaID else { return "手动添加" }
        return items.first { $0.id == id }?.title ?? "原媒体已移除"
    }
    func canReplay(_ word: VocabularyRecord) -> Bool { VocabularyPlaybackSource(word:word,items:items) != nil }
    func replay(_ word: VocabularyRecord) async -> Bool {
        guard let source=VocabularyPlaybackSource(word:word,items:items),let item=items.first(where:{$0.id == source.mediaID}) else {
            vocabularyError="原媒体已移除或无法定位，请在资料库重新定位。";return false
        }
        open(item);await loadPlayer(item)
        guard selectedContentID == item.id,playback.item?.id == item.id,!playback.loading,playback.error == nil else { return false }
        await playback.playSentence(startMs:source.startMs,endMs:source.endMs)
        return playback.error == nil
    }
    func explain(_ word: VocabularyRecord) async throws -> String {
        guard let store=repository?.store else { throw LingoError.message("用户数据库尚未打开。") }
        guard !word.sentenceEN.isEmpty else { throw LingoError.message("此词条没有来源原句，无法提供语境解释。") }
        guard let result=try await LookupServices.explanation(store:store,lemma:word.lemma,sentence:word.sentenceEN,loadSecrets:{ [keychain] in try keychain.load() },request:{ try await DeepSeekExplainer(apiKey:$0).explain(lemma:$1,sentence:$2) }) else { throw LingoError.message("请先在设置保存此设备的 DeepSeek Key。") }
        return result.text
    }
    func refresh() async {
        guard !loading,let repository else { return }
        loading=true;defer { loading=false }
        var failureMessage: String?
        do { try await repository.refresh(loadSecrets:{ try self.keychain.load() },onChange:{ self.snapshot() }) }
        catch { failureMessage=contentErrorMessage(error) }
        snapshot(contentError:failureMessage)
    }
    private func contentErrorMessage(_ error: Error) -> String {
        let message=error.localizedDescription
        if (error as NSError).domain == NSURLErrorDomain || message.contains("NSURLErrorDomain") {
            return "网络连接失败，请检查网络后重试。"
        }
        return message
    }
    func refreshKeyStatus() throws {
        let secrets=try keychain.load();savedAccess = !secrets.accessKeyID.isEmpty;savedSecret = !secrets.secretAccessKey.isEmpty;savedAI = !secrets.deepSeekKey.isEmpty
    }
    func saveR2(access: String,secret: String,clear: Bool=false) throws {
        guard let repository else { throw LingoError.message("用户数据库尚未打开。") }
        let configuration=R2Configuration(endpoint:endpoint,bucket:bucket)
        if !clear { _=try configuration.validatedEndpoint() }
        var secrets=try keychain.load()
        let access=access.trimmingCharacters(in:.whitespacesAndNewlines),secret=secret.trimmingCharacters(in:.whitespacesAndNewlines)
        if clear { secrets.accessKeyID="";secrets.secretAccessKey="" }
        else {
            if !access.isEmpty { secrets.accessKeyID=access }
            if !secret.isEmpty { secrets.secretAccessKey=secret }
        }
        try keychain.save(secrets)
        if !clear {
            try repository.store.setSetting("r2.endpoint",value:endpoint)
            try repository.store.setSetting("r2.bucket",value:bucket)
            try repository.configure(configuration);snapshot()
        }
        try refreshKeyStatus()
    }
    func saveAI(key: String,clear: Bool=false) throws {
        var secrets=try keychain.load()
        let key=key.trimmingCharacters(in:.whitespacesAndNewlines)
        if clear { secrets.deepSeekKey="" }
        else if !key.isEmpty { secrets.deepSeekKey=key }
        else if secrets.deepSeekKey.isEmpty { throw LingoError.message("请先输入 DeepSeek API Key，再保存或测试连接。") }
        try keychain.save(secrets);try refreshKeyStatus()
    }
    func testAI() async throws -> String {
        _=try await DeepSeekConnection.test(apiKey:keychain.load().deepSeekKey)
        return "连接成功 · \(DeepSeekConnection.model) 可用"
    }
    func preference(_ key: String,value: String) {
        do {
            guard let store=repository?.store else { throw LingoError.message("用户数据库尚未打开。") }
            let loggedKeys: Set<String>=["subtitle.en","subtitle.zh","transcript.follow","lookup.pause","playback.speed","player.subtitle.en","player.subtitle.zh","player.subtitle.mode"]
            if loggedKeys.contains(key) {
                let old=try store.setting(key) ?? "default",origin=Thread.callStackSymbols.prefix(8).joined(separator:" | ")
                preferenceLog.notice("write model=\(String(describing:ObjectIdentifier(self)),privacy:.public) key=\(key,privacy:.public) old=\(old,privacy:.public) new=\(value,privacy:.public) origin=\(origin,privacy:.public)")
            }
            try store.setSetting(key,value:value)
        } catch { errorMessage=error.localizedDescription }
    }
    /// Only fixed playback flags and a model identity are logged; never service keys,
    /// endpoints, sentences, media titles or signed URLs.
    private func logPreferenceState(_ event: String) {
        let stored=(try? repository?.store.setting("subtitle.en")) ?? "default"
        preferenceLog.notice("\(event,privacy:.public) model=\(String(describing:ObjectIdentifier(self)),privacy:.public) en=\(self.english,privacy:.public) zh=\(self.chinese,privacy:.public) follow=\(self.autoFollow,privacy:.public) pauseLookup=\(self.pauseLookup,privacy:.public) storedEN=\(stored,privacy:.public)")
    }
    func importFiles(_ urls: [URL]) async {
        guard !importing,let repository else { return }
        let media=urls.filter { LocalMediaFiles.kind(for:$0) != nil }
        guard !media.isEmpty else { errorMessage="请选择媒体；可同时选择同名 .en.srt / .zh.srt 和封面。";return }
        importing=true;defer { importing=false }
        errorMessage=nil
        var failures: [String]=[]
        for url in media {
            do { try await repository.importMedia(url,selected:urls);snapshot() }
            catch { failures.append("\(url.lastPathComponent)：\(error.localizedDescription)") }
        }
        if !failures.isEmpty { errorMessage=failures.joined(separator:"\n") }
    }
    func remove(_ item: ContentItem) {
        do {
            guard let repository else { throw LingoError.message("用户数据库尚未打开。") }
            try repository.remove(item)
            if playback.item?.id == item.id { lookup?.close(allowResume:false);playback.unload() }
            if selectedContentID == item.id { selectedContentID=nil }
            snapshot()
        } catch { errorMessage=error.localizedDescription }
    }
    func edit(_ item: ContentItem,difficulty: String,category: String) -> Bool {
        do {
            guard let repository else { throw LingoError.message("用户数据库尚未打开。") }
            try repository.edit(item,difficulty:difficulty,category:category);snapshot();return true
        }
        catch { errorMessage=error.localizedDescription;return false }
    }
    func open(_ item: ContentItem) { lookup?.close(allowResume:false);selectedContentID=item.id }
    func cyclePlayerSubtitles() {
        playerSubtitleMode=playerSubtitleMode.next
        preference("player.subtitle.mode",value:playerSubtitleMode.rawValue)
    }
    func loadPlayer(_ item: ContentItem,force: Bool=false) async {
        // A cached/disappearing page must not reload its item after a newer selection.
        guard selectedContentID == nil || selectedContentID == item.id else { return }
        guard let repository,let mediaCache else { return }
        if playback.item?.id != item.id || force { lookup?.close(allowResume:false) }
        await playback.load(item,store:repository.store,rate:Float(speed),force:force,onSave:{ [weak self,weak repository] in
            do { try repository?.reload();self?.snapshot() } catch { self?.errorMessage="播放记录显示刷新失败。" }
        },resolve:{ try await repository.playbackMedia(item,mediaCache:mediaCache,loadSecrets:{ [keychain] in try keychain.load() }) })
        audio?.update(force:true);cacheBytes=mediaCache.usage
    }
    func leavePlayer() {
        lookup?.close(allowResume:false);playback.flush()
        if playback.item?.kind == .video { playback.pause() }
    }
    func background() {
        playback.flush()
        if playback.item?.kind == .video { lookup?.close(allowResume:false);playback.setPlaying(false) }
    }
    func setCacheLimit(_ value: Int64) {
        do { try mediaCache?.setCapacity(value);cacheLimit=value;preference("cache.media.limit",value:String(value));cacheBytes=mediaCache?.usage ?? 0 }
        catch { errorMessage="缓存容量调整失败，请重试。" }
    }
    func clearMediaCache() {
        logPreferenceState("clear.begin")
        defer { logPreferenceState("clear.end") }
        playback.stopCaching()
        do { try mediaCache?.clear();cacheBytes=mediaCache?.usage ?? 0 }
        catch { errorMessage="媒体缓存清除失败，请重试。" }
    }

}
