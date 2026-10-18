import Foundation
import CryptoKit

public struct ContentItem: Identifiable, Codable, Equatable {
    public enum Source: String, Codable { case local, r2 }
    public var id: String
    public var title: String
    public var kind: LibraryItem.Kind
    public var source: Source
    public var addedAt: String
    public var mediaKey: String
    public var englishKey: String?
    public var chineseKey: String?
    public var coverPath: String?
    public var durationMs: Int?
    public var difficulty: String?
    public var category: String?
    public var managedFilename: String?
    public var bookmark: Data?
    public var folderBookmark: Data?
    public var missing: Bool = false
    public var positionMs: Int = 0
    public var completed: Bool = false
    public var lastPlayed: String?
    public var weekSeconds: Double = 0
    public init(id: String,title: String,kind: LibraryItem.Kind,source: Source,addedAt: String,mediaKey: String,englishKey: String? = nil,chineseKey: String? = nil,coverPath: String? = nil,durationMs: Int? = nil,difficulty: String? = nil,category: String? = nil,bookmark: Data? = nil,folderBookmark: Data? = nil) {
        self.id=id;self.title=title;self.kind=kind;self.source=source;self.addedAt=addedAt;self.mediaKey=mediaKey;self.englishKey=englishKey;self.chineseKey=chineseKey;self.coverPath=coverPath;self.durationMs=durationMs;self.difficulty=difficulty;self.category=category;self.bookmark=bookmark;self.folderBookmark=folderBookmark
    }
    public var progress: Double? { guard let durationMs,durationMs>0 else { return nil };return min(1,Double(positionMs)/Double(durationMs)) }
    public var remainingMs: Int? { durationMs.map { max(0,$0-positionMs) } }
    public static func remote(_ item: LibraryItem) -> Self {
        Self(id:item.id,title:item.title,kind:item.type,source:.r2,addedAt:item.addedAt,mediaKey:item.mediaKey,englishKey:item.subtitleENKey,chineseKey:item.subtitleZHKey)
    }
    public var sortDate: Date {
        let parser=ISO8601DateFormatter()
        let value=lastPlayed ?? addedAt
        if let date=parser.date(from:value) { return date }
        parser.formatOptions.insert(.withFractionalSeconds)
        return parser.date(from:value) ?? .distantPast
    }
    public func matches(_ filter: String) -> Bool {
        switch filter { case "视频":return kind == .video; case "播客":return kind == .audio;case "继续学习":return positionMs>0 && !completed && (durationMs.map { positionMs<$0 } ?? true)
        case "初级","中级","高级":return source == .local && difficulty == filter; default:return true }
    }
}
public struct CachedLibrary: Codable {
    public let identity: String
    public let fetchedAt: Date
    public let index: LibraryIndex
}
public struct IndexCache {
    public let directory: URL
    public init(directory: URL) throws { self.directory=directory;try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true) }
    public static func digest(_ value: String) -> String { SHA256.hash(data:Data(value.utf8)).map { String(format:"%02x",$0) }.joined() }
    public static func identity(_ configuration: R2Configuration) -> String { digest(configuration.endpoint.trimmingCharacters(in:.whitespacesAndNewlines).lowercased()+"\n"+configuration.bucket) }
    private func url(_ identity: String) -> URL { directory.appendingPathComponent(identity+".json") }
    public func save(_ index: LibraryIndex, identity: String,date: Date = Date()) throws {
        try JSONEncoder().encode(CachedLibrary(identity:identity,fetchedAt:date,index:index)).write(to:url(identity),options:.atomic)
    }
    public func load(identity: String) throws -> CachedLibrary? {
        let file=url(identity);guard FileManager.default.fileExists(atPath:file.path) else { return nil }
        let cached=try JSONDecoder().decode(CachedLibrary.self,from:Data(contentsOf:file))
        guard cached.identity == identity else { throw LingoError.message("缓存来源不匹配，请刷新索引。") };return cached
    }
    public func resourceURL(identity: String,id: String,key: String,updatedAt: String) -> URL {
        directory.appendingPathComponent(Self.digest(identity+"\n"+id+"\n"+key+"\n"+updatedAt)+".cache")
    }
}

public extension IndexCache {
    func refresh(identity: String,fetch: () async throws -> LibraryIndex) async throws -> (snapshot: CachedLibrary,stale: Bool) {
        do {
            let index=try await fetch();let date=Date()
            try save(index,identity:identity,date:date)
            return (CachedLibrary(identity:identity,fetchedAt:date,index:index),false)
        } catch {
            if let previous=try load(identity:identity) { return (previous,true) }
            throw error
        }
    }
}
