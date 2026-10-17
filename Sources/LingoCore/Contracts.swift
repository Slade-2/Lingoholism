import Foundation

public struct LibraryIndex: Codable, Equatable {
    public let version: Int
    public let updatedAt: String
    public let items: [LibraryItem]
    enum CodingKeys: String, CodingKey { case version, items; case updatedAt = "updated_at" }
    public static func decode(_ data: Data) throws -> Self {
        let index = try JSONDecoder().decode(Self.self, from: data)
        guard index.version == 1 else { throw LingoError.message("此 library.json 版本暂不支持。") }
        guard Set(index.items.map(\.id)).count == index.items.count else { throw LingoError.message("内容索引包含重复 ID，请在 R2-Tools 中检查。") }
        return index
    }
}
public struct LibraryItem: Codable, Identifiable, Equatable {
    public enum Kind: String, Codable { case video, audio }
    public let id: String
    public let title: String
    public let type: Kind
    public let mediaKey: String
    public let subtitleENKey: String?
    public let subtitleZHKey: String?
    public let coverKey: String?
    public let sizeBytes: Int64
    public let addedAt: String
    enum CodingKeys: String, CodingKey {
        case id,title,type
        case mediaKey = "media_key", subtitleENKey = "subtitle_en_key", subtitleZHKey = "subtitle_zh_key", coverKey = "cover_key", sizeBytes = "size_bytes", addedAt = "added_at"
    }
}
/// M1 interface boundaries. Implement media integration, explanation and SRS in their milestones.
public protocol ContentSource { func fetchIndex() async throws -> LibraryIndex }
public protocol ContextExplaining { func explain(lemma: String, sentence: String) async throws -> String }
public protocol EntitlementChecking { var isUnlocked: Bool { get } }
public struct PersonalEntitlement: EntitlementChecking { public init() {} ; public let isUnlocked = true }
public protocol MediaRepository { func allItems() throws -> [LibraryItem] }
public struct EmptyMediaRepository: MediaRepository { public init() {}; public func allItems() throws -> [LibraryItem] { [] } }
public protocol ReviewScheduling { func nextInterval(state: ReviewState, rating: ReviewRating) -> TimeInterval }
public struct ReviewState: Equatable {
    public var interval: TimeInterval
    public var ease: Double
    public var repetitions: Int
    public var lapses: Int
    public init(interval: TimeInterval = 0,ease: Double = 2.5,repetitions: Int = 0,lapses: Int = 0) { self.interval=interval;self.ease=ease;self.repetitions=repetitions;self.lapses=lapses }
}
public enum ReviewRating: String,CaseIterable { case again, hard, good, easy }
public protocol PlaybackControlling: AnyObject { func seek(to milliseconds: Int); func pause() }
public protocol ListeningStrategy { func cueDidEnd(_ cueID: String, playback: PlaybackControlling) }
