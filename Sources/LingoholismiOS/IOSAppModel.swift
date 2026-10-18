import SwiftUI
import LingoCore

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
    @Published var pauseLookup=true
    @Published var speed=1.0
    @Published var dictionaryVersion="未安装"
    @Published var statistics=LearningStatistics(daily:[:])
    @Published var words=0
    @Published var due=0
    @Published var selectedContentID: String?
    private(set) var repository: ContentRepository?
    private(set) var dictionary: DictionaryWorker?
    private let keychain=KeychainStore(service:"com.slade2.lingoholism.ios.v1")
    private var started=false
    var recent: ContentItem? { ContentCatalog.recent(items) }
    var selectedContent: ContentItem? { items.first { $0.id == selectedContentID } }
    init() {
        do {
            let root=try FileManager.default.url(for:.applicationSupportDirectory,in:.userDomainMask,appropriateFor:nil,create:true).appendingPathComponent("Lingoholism",isDirectory:true)
            try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
            let store=try UserStore(url:root.appendingPathComponent("user.sqlite"))
            endpoint=try store.setting("r2.endpoint") ?? "";bucket=try store.setting("r2.bucket") ?? "media"
            pauseLookup=try store.setting("lookup.pause") != "false"
            speed=Double(try store.setting("playback.speed") ?? "1") ?? 1
            repository=try ContentRepository(store:store,cache:IndexCache(directory:root.appendingPathComponent("ContentCache")),files:ManagedMediaFiles(directory:root.appendingPathComponent("Media")),configuration:R2Configuration(endpoint:endpoint,bucket:bucket))
            snapshot()
        } catch { errorMessage="用户数据库无法打开，请重新启动。\(error.localizedDescription)" }
        // A dictionary failure does not block content or settings.
        if let url=Bundle.main.url(forResource:"ecdict",withExtension:"sqlite") { dictionary=DictionaryWorker(url:url);dictionaryVersion="ECDICT · 本机只读词典" }
        else { dictionaryVersion="词典资源缺失，请重新构建 App。" }
    }
    func start() async {
        guard !started else { return };started=true
        do { try refreshKeyStatus() } catch { errorMessage=error.localizedDescription }
        if !endpoint.isEmpty { await refresh() }
    }
    func snapshot() {
        guard let repository else { return }
        items=repository.items;stale=repository.stale;fetchedAt=repository.fetchedAt;contentMessage=repository.errorMessage
        do {
            let counts=try repository.store.counts();words=counts.words;due=counts.due
            statistics=LearningStatistics(daily:try repository.store.dailySeconds())
        } catch { errorMessage=error.localizedDescription }
    }
    func refresh() async {
        guard !loading,let repository else { return }
        loading=true;defer { loading=false }
        do { try await repository.refresh(loadSecrets:{ try self.keychain.load() },onChange:{ self.snapshot() }) }
        catch { contentMessage=error.localizedDescription }
        snapshot()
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
            try store.setSetting(key,value:value)
        } catch { errorMessage=error.localizedDescription }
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
}
