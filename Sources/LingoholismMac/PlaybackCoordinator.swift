import AVFoundation
import LingoCore

typealias PlaybackCoordinator = LingoCore.PlaybackCoordinator
typealias PlaybackClock = LingoCore.PlaybackClock

@MainActor extension PlaybackCoordinator {
    func load(_ item: ContentItem,model: AppModel,force: Bool=false) async {
        guard force || self.item?.id != item.id else { return }
        model.lookup.close(allowResume:false);model.lookup.hideHover()
        await load(item,store:model.store,rate:Float(model.speed),force:force,onSave:{ [weak model] in
            do { try model?.rebuildContent() } catch { model?.persistenceError="播放记录显示刷新失败。" }
        },resolve:{
            var scopes: [URL]=[]
            do {
            let url: URL
            var english="",chinese="",failures: [String]=[]
            if item.source == .local {
                guard let data=item.bookmark else { throw LingoError.message("文件缺失，请在资料库重新定位。") }
                url=try LocalContentImporter.resolve(data)
                if url.startAccessingSecurityScopedResource() { scopes.append(url) }
                var folder=url.deletingLastPathComponent()
                if let data=item.folderBookmark { folder=try LocalContentImporter.resolve(data);if folder.startAccessingSecurityScopedResource() { scopes.append(folder) } }
                guard FileManager.default.isReadableFile(atPath:url.path) else { throw LingoError.message("原文件无法读取，请在资料库重新定位。") }
                for (key,label) in [(item.englishKey,"英文"),(item.chineseKey,"中文")] {
                    guard let key else { failures.append("缺\(label)字幕");continue }
                    do { let text=try String(contentsOf:folder.appendingPathComponent(key),encoding:.utf8);if label == "英文" { english=text } else { chinese=text } }
                    catch { failures.append("\(label)字幕无法读取") }
                }
            } else {
                let config=model.configuration,secrets=try await MacKeychainStore.loadAsync()
                url=try R2Signer.signedGET(configuration:config,secrets:secrets,key:item.mediaKey)
                let connection=R2Connection(configuration:config,secrets:secrets)
                guard let cache=model.contentCache,let index=model.remoteIndex,let raw=index.items.first(where:{ model.remoteMediaID($0.id) == item.id }) else { throw LingoError.message("索引不可用，请刷新资料库。") }
                for (key,label) in [(item.englishKey,"英文"),(item.chineseKey,"中文")] {
                    guard let key else { failures.append("缺\(label)字幕");continue }
                    do { let path=try await connection.cachedResource(cache:cache,id:raw.id,key:key,updatedAt:index.updatedAt);let text=try String(contentsOf:path,encoding:.utf8);if label == "英文" { english=text } else { chinese=text } }
                    catch { failures.append("\(label)字幕加载失败，可重试") }
                }
            }

                return PlaybackMedia(url:url,english:english,chinese:chinese,failures:failures,scopes:scopes,refreshURL:item.source == .r2 ? {
                    let secrets=try await MacKeychainStore.loadAsync()
                    return try R2Signer.signedGET(configuration:model.configuration,secrets:secrets,key:item.mediaKey)
                } : nil)
            } catch { for url in scopes { url.stopAccessingSecurityScopedResource() };throw error }
        })
    }
}
