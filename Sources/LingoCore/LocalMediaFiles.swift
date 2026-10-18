import Foundation

/// One pairing rule for both platforms. An unlabelled .srt has no inferred language.
public enum LocalMediaFiles {
    public static let videoExtensions: Set<String> = ["mp4","mov","m4v"]
    public static let audioExtensions: Set<String> = ["mp3","m4a","aac","wav","aiff","aif","caf"]
    public static func kind(for url: URL) -> LibraryItem.Kind? {
        let ext=url.pathExtension.lowercased()
        return videoExtensions.contains(ext) ? .video : audioExtensions.contains(ext) ? .audio : nil
    }
    public static func companion(media: URL,suffix: String,candidates: [URL]) -> URL? {
        let name=(media.deletingPathExtension().lastPathComponent+suffix).lowercased()
        let parent=media.deletingLastPathComponent().standardizedFileURL
        return candidates.sorted { $0.lastPathComponent<$1.lastPathComponent }.first {
            $0.deletingLastPathComponent().standardizedFileURL == parent && $0.lastPathComponent.lowercased() == name
        }
    }
}

/// UUID directories and relative filenames survive iOS container relocation and backup restore.
public struct ManagedMediaFiles {
    public let directory: URL
    public init(directory: URL) throws {
        self.directory=directory.standardizedFileURL
        try FileManager.default.createDirectory(at:self.directory,withIntermediateDirectories:true)
    }
    public func folder(id: String) throws -> URL {
        guard UUID(uuidString:id) != nil else { throw LingoError.message("本地媒体 ID 无效。") }
        return directory.appendingPathComponent(id,isDirectory:true)
    }
    public func file(id: String,name: String) throws -> URL {
        guard !name.isEmpty,name != ".",name != "..",!name.contains("/"),!name.contains("\\") else { throw LingoError.message("本地媒体路径无效。") }
        return try folder(id:id).appendingPathComponent(name)
    }
    public func mediaURL(_ item: ContentItem) throws -> URL {
        guard item.source == .local,let name=item.managedFilename else { throw LingoError.message("此条目不是沙盒导入内容。") }
        return try file(id:item.id,name:name)
    }
    public func discard(id: String) throws {
        let target=try folder(id:id)
        if FileManager.default.fileExists(atPath:target.path) { try FileManager.default.removeItem(at:target) }
    }
    /// Move first; if the database transaction fails, restore files and leave the record intact.
    public func remove(_ item: ContentItem,store: UserStore) throws {
        _=try mediaURL(item)
        let target=try folder(id:item.id)
        let trash=directory.appendingPathComponent(".removing-"+UUID().uuidString)
        let exists=FileManager.default.fileExists(atPath:target.path)
        if exists { try FileManager.default.moveItem(at:target,to:trash) }
        do { try store.removeLocal(id:item.id) }
        catch { if exists { try? FileManager.default.moveItem(at:trash,to:target) };throw error }
        if exists { try FileManager.default.removeItem(at:trash) }
    }
}
