import Foundation
import AVFoundation
import LingoCore

@MainActor extension AppModel {
    var configuration: R2Configuration { R2Configuration(endpoint:endpoint,bucket:bucket) }
    func remoteMediaID(_ id: String) -> String { "r2:"+IndexCache.identity(configuration)+":"+id }
    func loadContentCache() throws {
        remoteIndex=nil;cachedIndex=false
        if let cached=try contentCache?.load(identity:IndexCache.identity(configuration)) {
            remoteIndex=cached.index;cachedIndex=true;lastSync=cached.fetchedAt.formatted(date:.abbreviated,time:.shortened)
        }
    }
    func rebuildContent() throws {
        var local=try store?.localContent() ?? []
        for index in local.indices {
            if let bookmark=local[index].bookmark,let url=try? LocalContentImporter.resolve(bookmark) {
                let scope=url.startAccessingSecurityScopedResource();local[index].missing = !FileManager.default.isReadableFile(atPath:url.path)
                if scope { url.stopAccessingSecurityScopedResource() }
            } else { local[index].missing=true }
        }
        var remote=(remoteIndex?.items ?? []).map(ContentItem.remote)
        if let cache=contentCache,let index=remoteIndex {
            for i in remote.indices {
                remote[i].id=remoteMediaID(index.items[i].id)
                if let key=index.items[i].coverKey {
                    let path=cache.resourceURL(identity:IndexCache.identity(configuration),id:index.items[i].id,key:key,updatedAt:index.updatedAt)
                    if FileManager.default.fileExists(atPath:path.path) { remote[i].coverPath=path.path }
                }
            }
        }
        mediaItems=try store?.decorate(local+remote) ?? []
        mediaItems.sort { $0.sortDate == $1.sortDate ? $0.id<$1.id : $0.sortDate>$1.sortDate }
        if let store { let counts=try store.counts();words=counts.words;due=counts.due;stats=LearningStatistics(daily:try store.dailySeconds()) }
    }
    func startContent() async {
        guard !contentStarted else { return };contentStarted=true
        if !endpoint.isEmpty { await refreshContent() }
    }
    func refreshContent() async {
        guard !contentLoading else { return };contentLoading=true;contentError=nil;contentErrorIsLocal=false
        defer { contentLoading=false }
        let requestedConfiguration=configuration
        do {
            do { try loadContentCache() }
            catch { remoteIndex=nil;cachedIndex=false }
            try rebuildContent()
            let secrets=try await KeychainReader.load()
            savedAccess = !secrets.accessKeyID.isEmpty; savedSecret = !secrets.secretAccessKey.isEmpty; savedDeepSeek = !secrets.deepSeekKey.isEmpty
            let connection=R2Connection(configuration:requestedConfiguration,secrets:secrets)
            guard let cache=contentCache else { throw LingoError.message("内容缓存无法打开。") }
            let result=try await cache.refresh(identity:IndexCache.identity(requestedConfiguration)) { try await connection.fetchIndex() }
            guard IndexCache.identity(configuration) == IndexCache.identity(requestedConfiguration) else { try loadContentCache();try rebuildContent();return }
            let index=result.snapshot.index
            remoteIndex=index;cachedIndex=result.stale;lastSync=result.snapshot.fetchedAt.formatted(date:.abbreviated,time:.shortened)
            if result.stale {
                contentError="同步失败，正在显示上次缓存，数据可能过期。请检查网络后重试。"
                r2Status="缓存索引 · 数据可能过期";try rebuildContent();return
            }
            r2Status="同步成功 · \(index.items.count) 个条目";savePreference("r2.lastSync",lastSync);savePreference("r2.status",r2Status)
            try rebuildContent()
            // Resources are private downloads. No remote images use AsyncImage or persistent signed URLs.
            for item in index.items {
                guard IndexCache.identity(configuration) == IndexCache.identity(requestedConfiguration) else { return }
                for key in [item.coverKey,item.subtitleENKey,item.subtitleZHKey].compactMap({ $0 }) {
                    do { _=try await connection.cachedResource(cache:cache,id:item.id,key:key,updatedAt:index.updatedAt) }
                    catch { contentError="部分封面或字幕下载失败，可保留索引浏览并刷新重试。" }
                }
                let url=try R2Signer.signedGET(configuration:requestedConfiguration,secrets:secrets,key:item.mediaKey)
                if let duration=await remoteDuration(url:url) { try store?.setDuration(mediaID:"r2:"+IndexCache.identity(requestedConfiguration)+":"+item.id,milliseconds:duration) }
                try rebuildContent()
            }
        } catch {
            cachedIndex=remoteIndex != nil
            contentError=cachedIndex ? "同步失败，正在显示上次缓存，数据可能过期。请检查网络与设置后重试。" : "无法同步资料库，请检查网络、R2 配置和 Keychain 授权后重试。"
            r2Status=contentError!;savePreference("r2.status",r2Status)
        }
    }
    private func remoteDuration(url: URL) async -> Int? {
        let asset=AVURLAsset(url:url,options:[AVURLAssetPreferPreciseDurationAndTimingKey:false])
        return await withTaskGroup(of:Int?.self) { group in
            group.addTask {
                guard let duration=try? await asset.load(.duration) else { return nil }
                let seconds=duration.seconds
                return seconds.isFinite && seconds>0 ? Int(seconds*1000) : nil
            }
            group.addTask {
                do { try await Task.sleep(for:.seconds(12)) } catch { return nil }
                asset.cancelLoading();return nil
            }
            let result=await group.next() ?? nil
            group.cancelAll();asset.cancelLoading()
            return result
        }
    }
    func importFiles(audioOnly: Bool=false) {
        let urls=LocalContentImporter.chooseFiles(audioOnly:audioOnly)
        Task { await importURLs(urls) }
    }
    func importURLs(_ urls: [URL]) async {
        guard !importing else { contentError="正在导入，请完成后再试。";return }
        guard let cache=contentCache,let store else { return }
        var folders: [URL:URL]=[:]
        contentError=nil;contentErrorIsLocal=true
        importing=true;defer { importing=false }
        for url in urls {
            do {
                let parent=url.deletingLastPathComponent().standardizedFileURL
                var folder=folders[parent]
                if folder == nil {
                    for data in try store.folderBookmarks()+store.localContent().compactMap(\.folderBookmark) {
                        if let resolved=try? LocalContentImporter.resolve(data),resolved.standardizedFileURL == parent { folder=resolved;break }
                    }
                }
                if folder == nil { folder=LocalContentImporter.authorizeFolder(for:url) }
                guard let folder else { throw LingoError.message("导入已取消：需要选择媒体所在文件夹，以持久读取字幕与封面。") }
                folders[parent]=folder
                let folderAccess=folder.startAccessingSecurityScopedResource()
                do { try store.saveFolder(bookmark:LocalContentImporter.bookmark(folder),pathIdentity:IndexCache.digest(folder.standardizedFileURL.path)) }
                catch { if folderAccess { folder.stopAccessingSecurityScopedResource() };throw error }
                if folderAccess { folder.stopAccessingSecurityScopedResource() }
                let existing=try store.localContent().first { item in item.bookmark.flatMap { try? LocalContentImporter.resolve($0) }?.standardizedFileURL == url.standardizedFileURL }
                var item=try await LocalContentImporter.inspect(url:url,folder:folder,id:existing?.id ?? UUID().uuidString,cache:cache.directory)
                if let existing { item.addedAt=existing.addedAt;item.difficulty=existing.difficulty;item.category=existing.category }
                try store.saveLocal(item);try rebuildContent()
            } catch { contentErrorIsLocal=true;contentError=error.localizedDescription }
        }
    }
    func removeContent(_ item: ContentItem) {
        do { guard item.source == .local else { return };try store?.removeLocal(id:item.id);try rebuildContent() }
        catch { contentErrorIsLocal=true;contentError=error.localizedDescription }
    }
    func editContent(_ item: ContentItem,difficulty: String,category: String) {
        do { guard item.source == .local else { return };var updated=item;updated.difficulty=difficulty.isEmpty ? nil : difficulty;updated.category=category.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty ? nil : category;try store?.saveLocal(updated);try rebuildContent() }
        catch { contentErrorIsLocal=true;contentError=error.localizedDescription }
    }
    func relocate(_ item: ContentItem) {
        guard item.source == .local else { return }
        let urls=LocalContentImporter.chooseFiles(audioOnly:item.kind == .audio)
        guard let url=urls.first,let folder=LocalContentImporter.authorizeFolder(for:url),let cache=contentCache else { return }
        Task {
            do {
                var updated=try await LocalContentImporter.inspect(url:url,folder:folder,id:item.id,cache:cache.directory)
                guard updated.kind == item.kind else { throw LingoError.message("请选择相同媒体类型的文件。") }
                updated.title=item.title;updated.addedAt=item.addedAt;updated.difficulty=item.difficulty;updated.category=item.category
                if let bookmark=updated.folderBookmark { try store?.saveFolder(bookmark:bookmark,pathIdentity:IndexCache.digest(folder.standardizedFileURL.path)) }
                try store?.saveLocal(updated);try rebuildContent()
            } catch { contentErrorIsLocal=true;contentError=error.localizedDescription }
        }
    }
    func openContent(_ item: ContentItem) {
        lookup.close(allowResume:false);lookup.hideHover()
        selectedMedia=item;route=item.kind == .audio ? .audio : .video
    }
}
