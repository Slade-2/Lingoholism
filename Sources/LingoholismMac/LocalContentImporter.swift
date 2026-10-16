import AppKit
import AVFoundation
import LingoCore
import UniformTypeIdentifiers

@MainActor enum LocalContentImporter {
    static let videoExtensions: Set<String>=["mp4","mov","m4v"]
    static let audioExtensions: Set<String>=["mp3","m4a","aac","wav","aiff","aif","caf"]
    static func resolve(_ bookmark: Data) throws -> URL {
        var stale=false
        return try URL(resolvingBookmarkData:bookmark,options:[.withSecurityScope,.withoutUI],relativeTo:nil,bookmarkDataIsStale:&stale)
    }
    static func bookmark(_ url: URL) throws -> Data { try url.bookmarkData(options:[.withSecurityScope,.securityScopeAllowOnlyReadAccess],includingResourceValuesForKeys:nil,relativeTo:nil) }
    static func chooseFiles(audioOnly: Bool) -> [URL] {
        let panel=NSOpenPanel();panel.allowsMultipleSelection=true;panel.canChooseDirectories=false
        panel.allowedContentTypes=audioOnly ? [.audio] : [.movie,.audio]
        panel.message="引用原文件，不复制媒体；仅支持 AVFoundation 可播放的格式。"
        return panel.runModal() == .OK ? panel.urls : []
    }
    static func authorizeFolder(for url: URL) -> URL? {
        let panel=NSOpenPanel();panel.canChooseDirectories=true;panel.canChooseFiles=false
        panel.directoryURL=url.deletingLastPathComponent();panel.message="请选择媒体所在文件夹，授权一次以匹配同名双字幕和封面。此授权会保存。"
        guard panel.runModal() == .OK,let folder=panel.url,folder.standardizedFileURL == url.deletingLastPathComponent().standardizedFileURL else { return nil }
        return folder
    }
    static func inspect(url: URL,folder: URL,id: String = UUID().uuidString,cache: URL) async throws -> ContentItem {
        let ext=url.pathExtension.lowercased()
        guard videoExtensions.contains(ext) || audioExtensions.contains(ext) else { throw LingoError.message("不支持 \(ext.uppercased())。请使用 MP4/MOV/M4V 或 MP3/M4A 等原生格式；不支持 MKV/ASS。") }
        let scoped=url.startAccessingSecurityScopedResource(),folderScoped=folder.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() };if folderScoped { folder.stopAccessingSecurityScopedResource() } }
        guard FileManager.default.isReadableFile(atPath:url.path) else { throw LingoError.message("文件不可读取，请重新选择文件或授权所在文件夹。") }
        let names=try FileManager.default.contentsOfDirectory(atPath:folder.path)
        let stem=url.deletingPathExtension().lastPathComponent
        func companion(_ suffix: String) -> URL? { names.first(where: { $0.lowercased() == (stem+suffix).lowercased() }).map { folder.appendingPathComponent($0) } }
        let asset=AVURLAsset(url:url)
        guard try await asset.load(.isPlayable) else { throw LingoError.message("此文件的编码不受 AVFoundation 支持，未导入。") }
        let seconds=try await asset.load(.duration).seconds
        var item=ContentItem(id:id,title:stem,kind:videoExtensions.contains(ext) ? .video : .audio,source:.local,addedAt:ISO8601DateFormatter().string(from:Date()),mediaKey:"",englishKey:companion(".en.srt")?.lastPathComponent,chineseKey:companion(".zh.srt")?.lastPathComponent,durationMs:seconds.isFinite && seconds>0 ? Int(seconds*1000) : nil,bookmark:try bookmark(url),folderBookmark:try bookmark(folder))
        try FileManager.default.createDirectory(at:cache,withIntermediateDirectories:true)
        let destination=cache.appendingPathComponent(id+".jpg")
        var image: NSImage?
        if let cover=[".jpg",".jpeg",".png"].compactMap(companion).first { image=NSImage(contentsOf:cover) }
        if image == nil,item.kind == .audio {
            let metadata=(try? await asset.load(.commonMetadata)) ?? []
            if let artwork=metadata.first(where: { $0.commonKey == .commonKeyArtwork }),let data=try? await artwork.load(.dataValue) { image=NSImage(data:data) }
        }
        if image == nil,item.kind == .video {
            let generator=AVAssetImageGenerator(asset:asset);generator.appliesPreferredTrackTransform=true;generator.maximumSize=CGSize(width:800,height:600)
            if let frame=try? await generator.image(at:.zero) { image=NSImage(cgImage:frame.image,size:.zero) }
        }
        if let image,let tiff=image.tiffRepresentation,let bitmap=NSBitmapImageRep(data:tiff),let jpeg=bitmap.representation(using:.jpeg,properties:[.compressionFactor:0.85]) {
            try jpeg.write(to:destination,options:.atomic);item.coverPath=destination.path
        }
        return item
    }
}
