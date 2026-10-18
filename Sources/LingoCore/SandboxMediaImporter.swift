import Foundation
import AVFoundation
import ImageIO
import UniformTypeIdentifiers

/// File-provider reads and media inspection stay off the UI actor. The original is never modified.
public actor SandboxMediaImporter {
    private let files: ManagedMediaFiles
    public init(files: ManagedMediaFiles) { self.files=files }
    public func importMedia(_ source: URL,selected: [URL]) async throws -> ContentItem {
        guard let kind=LocalMediaFiles.kind(for:source) else { throw LingoError.message("请使用 MP4/MOV/M4V 或 MP3/M4A 等原生格式；不支持 MKV/ASS。") }
        let scopes=([source]+selected).filter { $0.startAccessingSecurityScopedResource() }
        defer { for url in scopes { url.stopAccessingSecurityScopedResource() } }
        let id=UUID().uuidString,folder=try files.folder(id:id)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        do {
            let siblings=(try? FileManager.default.contentsOfDirectory(at:source.deletingLastPathComponent(),includingPropertiesForKeys:nil)) ?? []
            let candidates=Array(Set(selected+siblings))
            let destination=try files.file(id:id,name:source.lastPathComponent)
            try copy(source,to:destination)
            let asset=AVURLAsset(url:destination)
            guard try await asset.load(.isPlayable) else { throw LingoError.message("此文件的编码不受 AVFoundation 支持，未导入。") }
            let seconds=try await asset.load(.duration).seconds
            func companion(_ suffix: String) -> URL? { LocalMediaFiles.companion(media:source,suffix:suffix,candidates:candidates) }
            var item=ContentItem(id:id,title:source.deletingPathExtension().lastPathComponent,kind:kind,source:.local,addedAt:ISO8601DateFormatter().string(from:Date()),mediaKey:"",durationMs:seconds.isFinite && seconds>0 ? Int(seconds*1000) : nil)
            item.managedFilename=source.lastPathComponent
            if let en=companion(".en.srt") { try copy(en,to:folder.appendingPathComponent(en.lastPathComponent));item.englishKey=en.lastPathComponent }
            if let zh=companion(".zh.srt") { try copy(zh,to:folder.appendingPathComponent(zh.lastPathComponent));item.chineseKey=zh.lastPathComponent }
            var artwork: CGImage?
            if let cover=[".jpg",".jpeg",".png"].compactMap(companion).first {
                let coverData=try read(cover)
                artwork=CGImageSourceCreateWithData(coverData as CFData,nil).flatMap { CGImageSourceCreateImageAtIndex($0,0,nil) }
            }
            if artwork == nil,kind == .audio {
                let metadata=(try? await asset.load(.commonMetadata)) ?? []
                if let entry=metadata.first(where:{$0.commonKey == .commonKeyArtwork}),let data=try? await entry.load(.dataValue) {
                    artwork=CGImageSourceCreateWithData(data as CFData,nil).flatMap { CGImageSourceCreateImageAtIndex($0,0,nil) }
                }
            }
            if artwork == nil,kind == .video {
                let generator=AVAssetImageGenerator(asset:asset)
                generator.appliesPreferredTrackTransform=true;generator.maximumSize=CGSize(width:800,height:600)
                artwork=try? await generator.image(at:.zero).image
            }
            if let artwork {
                let name=".lingoholism-cover.jpg",url=folder.appendingPathComponent(name)
                if let writer=CGImageDestinationCreateWithURL(url as CFURL,UTType.jpeg.identifier as CFString,1,nil) {
                    CGImageDestinationAddImage(writer,artwork,[kCGImageDestinationLossyCompressionQuality:0.85] as CFDictionary)
                    if CGImageDestinationFinalize(writer) { item.coverPath=name }
                }
            }
            return item
        } catch { try? files.discard(id:id);throw error }
    }
    private func copy(_ source: URL,to destination: URL) throws {
        var coordinationError: NSError?,result: Error?
        NSFileCoordinator().coordinate(readingItemAt:source,options:.withoutChanges,error:&coordinationError) { readable in
            do { try FileManager.default.copyItem(at:readable.resolvingSymlinksInPath(),to:destination) } catch { result=error }
        }
        if let error=coordinationError ?? result as NSError? { throw error }
    }
    private func read(_ source: URL) throws -> Data {
        var coordinationError: NSError?,result: Result<Data,Error>?
        NSFileCoordinator().coordinate(readingItemAt:source,options:.withoutChanges,error:&coordinationError) { url in result=Result { try Data(contentsOf:url) } }
        if let coordinationError { throw coordinationError }
        guard let result else { throw LingoError.message("无法读取配套封面。") }
        return try result.get()
    }
}
