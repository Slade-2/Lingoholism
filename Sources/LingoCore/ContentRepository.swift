import Foundation
import AVFoundation

/// Platform-neutral IDs, cached artwork, ordering and progress decoration.
public enum ContentCatalog {
    public static func remoteID(_ id: String,configuration: R2Configuration) -> String { "r2:"+IndexCache.identity(configuration)+":"+id }
    public static func remoteItems(index: LibraryIndex?,configuration: R2Configuration,cache: IndexCache?) -> [ContentItem] {
        guard let index else { return [] }
        return index.items.map { entry in
            var item=ContentItem.remote(entry)
            item.id=remoteID(entry.id,configuration:configuration)
            if let cache,let key=entry.coverKey {
                let url=cache.resourceURL(identity:IndexCache.identity(configuration),id:entry.id,key:key,updatedAt:index.updatedAt)
                if FileManager.default.fileExists(atPath:url.path) { item.coverPath=url.path }
            }
            return item
        }
    }
    public static func decorate(_ items: [ContentItem],store: UserStore) throws -> [ContentItem] {
        try store.decorate(items).sorted { $0.sortDate == $1.sortDate ? $0.id<$1.id : $0.sortDate>$1.sortDate }
    }
    public static func recent(_ items: [ContentItem]) -> ContentItem? {
        items.filter { $0.lastPlayed != nil }.max {
            if $0.lastPlayed == $1.lastPlayed { return $0.id<$1.id }
            return ($0.lastPlayed ?? "")<($1.lastPlayed ?? "")
        }
    }
}

/// iOS uses managed files; persistence/cache/signing are the same core services as macOS.
@MainActor public final class ContentRepository {
    public let store: UserStore
    public let cache: IndexCache
    public let files: ManagedMediaFiles
    public let importer: SandboxMediaImporter
    public private(set) var configuration: R2Configuration
    public private(set) var items: [ContentItem]=[]
    public private(set) var stale=false
    public private(set) var fetchedAt: Date?
    public private(set) var errorMessage: String?
    private var index: LibraryIndex?
    private var revision=0
    public init(store: UserStore,cache: IndexCache,files: ManagedMediaFiles,configuration: R2Configuration) throws {
        self.store=store;self.cache=cache;self.files=files;self.configuration=configuration
        importer=SandboxMediaImporter(files:files)
        try configure(configuration)
    }
    public func configure(_ configuration: R2Configuration) throws {
        revision+=1;self.configuration=configuration;index=nil;stale=false;fetchedAt=nil;errorMessage=nil
        do {
            if let cached=try cache.load(identity:IndexCache.identity(configuration)) {
                index=cached.index;stale=true;fetchedAt=cached.fetchedAt
            }
        } catch { errorMessage="索引缓存无法读取，请刷新重新获取。" }
        try reload()
    }
    public func reload() throws {
        var local=try store.localContent()
        for i in local.indices {
            guard local[i].managedFilename != nil else { local[i].missing=true;continue }
            local[i].missing = !FileManager.default.isReadableFile(atPath:try files.mediaURL(local[i]).path)
            if let name=local[i].coverPath { local[i].coverPath=try files.file(id:local[i].id,name:name).path }
        }
        items=try ContentCatalog.decorate(local+ContentCatalog.remoteItems(index:index,configuration:configuration,cache:cache),store:store)
    }
    /// Cache is shown before Keychain/network. Injected fetch supports the same offline path in tests.
    public func refresh(loadSecrets: () async throws -> ServiceSecrets,fetch: ((R2Connection) async throws -> LibraryIndex)? = nil,onChange: () -> Void = {}) async throws {
        let requested=configuration,generation=revision
        let identity=IndexCache.identity(requested)
        errorMessage=nil
        do {
            let secrets=try await loadSecrets()
            guard generation == revision else { return }
            let connection=R2Connection(configuration:requested,secrets:secrets)
            let result=try await cache.refresh(identity:identity) {
                if let fetch { return try await fetch(connection) }
                return try await connection.fetchIndex()
            }
            guard generation == revision else { return }
            index=result.snapshot.index;stale=result.stale;fetchedAt=result.snapshot.fetchedAt
            if stale { errorMessage="同步失败，正在显示上次缓存，数据可能过期。" }
            try reload();onChange()
            guard !stale else { return }
            for entry in result.snapshot.index.items {
                for key in [entry.coverKey,entry.subtitleENKey,entry.subtitleZHKey].compactMap({$0}) {
                    guard generation == revision else { return }
                    do { _=try await connection.cachedResource(cache:cache,id:entry.id,key:key,updatedAt:result.snapshot.index.updatedAt) }
                    catch { errorMessage="部分封面或字幕缓存失败，请刷新重试。" }
                }
                guard generation == revision else { return }
                try reload();onChange()
            }
        } catch {
            guard generation == revision else { return }
            stale=index != nil
            errorMessage=stale ? "同步失败，正在显示上次缓存，数据可能过期。" : error.localizedDescription
            try reload();onChange()
            if !stale { throw error }
        }
    }
    public func importMedia(_ url: URL,selected: [URL]) async throws {
        let item=try await importer.importMedia(url,selected:selected)
        do { try store.saveLocal(item) }
        catch { try? files.discard(id:item.id);throw error }
        try reload()
    }
    public func remove(_ item: ContentItem) throws { try files.remove(item,store:store);try reload() }
    public func edit(_ item: ContentItem,difficulty: String,category: String) throws {
        guard item.source == .local else { throw LingoError.message("R2 元数据由 R2-Tools 管理。") }
        guard var stored=try store.localContent().first(where:{$0.id == item.id}) else { throw LingoError.message("本地条目已移除。") }
        stored.difficulty=difficulty.isEmpty ? nil : difficulty
        let trimmed=category.trimmingCharacters(in:.whitespacesAndNewlines)
        stored.category=trimmed.isEmpty ? nil : trimmed
        try store.saveLocal(stored);try reload()
    }
}

@MainActor public extension ContentRepository {
    /// Complete media and cached subtitles are resolved before asking for any credentials.
    func playbackMedia(_ item: ContentItem,mediaCache: MediaCache,loadSecrets: () async throws -> ServiceSecrets) async throws -> PlaybackMedia {
        let requested=configuration,generation=revision
        var english="",chinese="",failures: [String]=[]
        if item.source == .local {
            let url=try files.mediaURL(item)
            guard FileManager.default.isReadableFile(atPath:url.path) else { throw LingoError.message("沙盒媒体文件缺失。") }
            for (key,label) in [(item.englishKey,"英文"),(item.chineseKey,"中文")] {
                guard let key else { failures.append("缺\(label)字幕");continue }
                do {
                    let text=try String(contentsOf:files.file(id:item.id,name:key),encoding:.utf8)
                    if label == "英文" { english=text } else { chinese=text }
                } catch { failures.append("\(label)字幕无法读取") }
            }
            return PlaybackMedia(url:url,english:english,chinese:chinese,failures:failures)
        }
        guard let index,let raw=index.items.first(where:{ContentCatalog.remoteID($0.id,configuration:requested) == item.id}) else { throw LingoError.message("索引不可用，请刷新。") }
        let handle=try mediaCache.open(mediaID:item.id,version:item.mediaKey+"|"+String(raw.sizeBytes)+"|"+index.updatedAt,fileExtension:(item.mediaKey as NSString).pathExtension)
        let complete=mediaCache.completedURL(handle)
        var secrets: ServiceSecrets?
        if complete == nil { secrets=try await loadSecrets() }
        guard generation == revision else { throw CancellationError() }
        for (key,label) in [(item.englishKey,"英文"),(item.chineseKey,"中文")] {
            guard let key else { failures.append("缺\(label)字幕");continue }
            let cached=cache.resourceURL(identity:IndexCache.identity(requested),id:raw.id,key:key,updatedAt:index.updatedAt)
            do {
                let path: URL
                if FileManager.default.fileExists(atPath:cached.path) { path=cached }
                else if complete != nil { failures.append("\(label)字幕未缓存");continue }
                else { path=try await R2Connection(configuration:requested,secrets:secrets!).cachedResource(cache:cache,id:raw.id,key:key,updatedAt:index.updatedAt) }
                let text=try String(contentsOf:path,encoding:.utf8)
                if label == "英文" { english=text } else { chinese=text }
            } catch { failures.append("\(label)字幕加载失败") }
        }
        guard generation == revision else { throw CancellationError() }
        if let complete { return PlaybackMedia(url:complete,english:english,chinese:chinese,failures:failures,resource:CachedMediaLease(cache:mediaCache,handle:handle)) }
        let credentials=secrets!
        let resource=try ProgressiveMediaResource(cache:mediaCache,handle:handle,sign:{ try R2Signer.signedGET(configuration:requested,secrets:credentials,key:item.mediaKey) })
        return PlaybackMedia(url:resource.asset.url,english:english,chinese:chinese,failures:failures,resource:resource,asset:resource.asset)
    }
}
private final class CachedMediaLease: PlaybackResource {
    let cache: MediaCache
    let handle: MediaCache.Handle
    init(cache: MediaCache,handle: MediaCache.Handle) { self.cache=cache;self.handle=handle;cache.pin(handle) }
    func stop() { cache.unpin(handle) }
    func stopCaching() {}
}
