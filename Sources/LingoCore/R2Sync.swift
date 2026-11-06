import Foundation
import Network

public enum SyncStamp {
    public static func now() -> String { string(from:Date()) }
    public static func string(from date: Date) -> String {
        let formatter=ISO8601DateFormatter();formatter.formatOptions=[.withInternetDateTime,.withFractionalSeconds]
        return formatter.string(from:date)
    }
    public static func after(_ previous: String?,now: Date=Date()) -> String {
        guard let previous else { return string(from:now) }
        return string(from:max(now,date(previous).addingTimeInterval(0.002)))
    }
    static func date(_ stamp: String) -> Date {
        let formatter=ISO8601DateFormatter()
        formatter.formatOptions=[.withInternetDateTime,.withFractionalSeconds]
        if let value=formatter.date(from:stamp) { return value }
        formatter.formatOptions=[.withInternetDateTime]
        return formatter.date(from:stamp) ?? .distantPast
    }
}

public struct SyncRecord: Codable, Equatable {
    public let key: String
    public let updatedAt: String
    public let deleted: Bool
    public let fields: [String:String]
    public init(key: String,updatedAt: String,deleted: Bool=false,fields: [String:String]=[:]) {
        self.key=key;self.updatedAt=updatedAt;self.deleted=deleted;self.fields=fields
    }
}
public struct SyncSnapshot: Codable, Equatable {
    public let version: Int
    public let vocabulary: [SyncRecord]
    public let progress: [SyncRecord]
    public let reviews: [SyncRecord]
    public init(vocabulary: [SyncRecord],progress: [SyncRecord],reviews: [SyncRecord]) {
        version=1;self.vocabulary=vocabulary;self.progress=progress;self.reviews=reviews
    }
    public static let empty=SyncSnapshot(vocabulary:[],progress:[],reviews:[])
    func validated() throws -> SyncSnapshot {
        guard version == 1 else { throw LingoError.message("同步数据版本不受支持。") }
        func check(_ records: [SyncRecord],columns: [String],validKey: (SyncRecord) -> Bool) throws {
            let allowed=Set(columns)
            for record in records {
                guard !record.key.isEmpty,SyncStamp.date(record.updatedAt) != .distantPast,
                      Set(record.fields.keys).isSubset(of:allowed),validKey(record),
                      record.deleted || (UUID(uuidString:record.fields["id"] ?? "") != nil && record.fields["updated_at"] == record.updatedAt)
                else { throw LingoError.message("同步数据格式无效，已停止写入。") }
            }
        }
        try check(vocabulary,columns:UserStore.syncWordColumns) { record in
            record.deleted ? record.fields.isEmpty : (record.fields["lemma"]?.lowercased() == record.key && (record.fields["source_media_id"] == nil || record.fields["source_media_id"]!.hasPrefix("r2:")))
        }
        try check(progress,columns:UserStore.syncProgressColumns) { !$0.deleted && $0.key.hasPrefix("r2:") && $0.fields["media_id"] == $0.key }
        try check(reviews,columns:UserStore.syncReviewColumns) { !$0.deleted && $0.fields["id"] == $0.key }
        return self
    }
}

public protocol SyncTransport {
    func read(_ key: String) async throws -> Data?
    func write(_ data: Data,to key: String) async throws
}

/// The write API accepts only fixed sync/ objects. It never receives a DeepSeek key.
public struct R2SyncTransport: SyncTransport {
    private let configuration: R2Configuration
    private let credentials: ServiceSecrets
    public init(configuration: R2Configuration,accessKeyID: String,secretAccessKey: String) {
        self.configuration=configuration
        credentials=ServiceSecrets(accessKeyID:accessKeyID,secretAccessKey:secretAccessKey)
    }
    public func read(_ key: String) async throws -> Data? {
        guard Self.allowed.contains(key) else { throw LingoError.message("同步读取路径无效。") }
        let url=try R2Signer.signedGET(configuration:configuration,secrets:credentials,key:key)
        let (data,status)=try await request(url,method:"GET",body:nil)
        if status == 404 { return nil }
        guard status == 200 else { throw NetworkFailure(status:status) }
        return data
    }
    public func write(_ data: Data,to key: String) async throws {
        guard Self.allowed.contains(key) else { throw LingoError.message("同步写入路径必须位于 sync/。") }
        let url=try R2Signer.signedSyncPUT(configuration:configuration,secrets:credentials,key:key)
        let (_,status)=try await request(url,method:"PUT",body:data)
        guard (200..<300).contains(status) else { throw NetworkFailure(status:status) }
    }
    private static let allowed: Set<String>=["sync/mac.json","sync/ios.json"]
    private func request(_ url: URL,method: String,body: Data?) async throws -> (Data,Int) {
        let config=URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest=20;config.timeoutIntervalForResource=30
        config.httpShouldSetCookies=false;config.urlCache=nil
        let session=URLSession(configuration:config,delegate:SyncNoRedirect(),delegateQueue:nil)
        defer { session.invalidateAndCancel() }
        var request=URLRequest(url:url);request.httpMethod=method;request.httpBody=body
        if body != nil { request.setValue("application/json",forHTTPHeaderField:"Content-Type") }
        let (data,response)=try await session.data(for:request)
        guard let http=response as? HTTPURLResponse else { throw LingoError.message("同步服务没有返回有效响应。") }
        return (data,http.statusCode)
    }
}
private final class SyncNoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession,task: URLSessionTask,willPerformHTTPRedirection response: HTTPURLResponse,newRequest request: URLRequest,completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}

public enum SyncMerge {
    public static func merge(_ snapshots: [SyncSnapshot]) -> SyncSnapshot {
        func merged(_ lists: [[SyncRecord]]) -> [SyncRecord] {
            var result: [String:SyncRecord]=[:]
            for record in lists.flatMap({$0}) {
                if let old=result[record.key] {
                    if compare(record,old)>0 { result[record.key]=record }
                } else { result[record.key]=record }
            }
            return result.values.sorted { $0.key<$1.key }
        }
        return SyncSnapshot(vocabulary:merged(snapshots.map(\.vocabulary)),progress:merged(snapshots.map(\.progress)),reviews:merged(snapshots.map(\.reviews)))
    }
    public static func compare(_ left: SyncRecord,_ right: SyncRecord) -> Int {
        let a=SyncStamp.date(left.updatedAt),b=SyncStamp.date(right.updatedAt)
        if a != b { return a>b ? 1 : -1 }
        if left.deleted != right.deleted { return left.deleted ? 1 : -1 }
        let x=left.fields.sorted { $0.key<$1.key }.description,y=right.fields.sorted { $0.key<$1.key }.description
        return x == y ? 0 : (x>y ? 1 : -1)
    }
}

@MainActor public final class R2SyncEngine {
    private let store: UserStore
    private let transport: SyncTransport
    private let ownKey: String
    public init(store: UserStore,transport: SyncTransport,device: String) throws {
        guard ["mac","ios"].contains(device) else { throw LingoError.message("同步设备类型无效。") }
        self.store=store;self.transport=transport;ownKey="sync/\(device).json"
    }
    public func synchronize() async throws {
        let otherKey=ownKey == "sync/mac.json" ? "sync/ios.json" : "sync/mac.json"
        let remote=try await [ownKey,otherKey].asyncMap { key -> SyncSnapshot in
            guard let data=try await transport.read(key) else { return .empty }
            return try JSONDecoder().decode(SyncSnapshot.self,from:data).validated()
        }
        // Re-read after the network awaits so an in-flight local edit cannot be overwritten.
        let local=try store.syncSnapshot()
        let winner=SyncMerge.merge([local]+remote)
        try store.applySync(winner,against:local,remote:remote)
        // Read again before upload to include local edits made during network awaits.
        let latest=SyncMerge.merge([winner,try store.syncSnapshot()])
        try await transport.write(JSONEncoder().encode(latest),to:ownKey)
    }
}
private extension Array {
    func asyncMap<T>(_ transform: (Element) async throws -> T) async throws -> [T] {
        var values: [T]=[]
        for element in self { values.append(try await transform(element)) }
        return values
    }
}

/// Retries are event driven: only an offline-to-online transition schedules a sync.
public final class SyncConnectivityMonitor {
    private let monitor=NWPathMonitor()
    private let lock=NSLock()
    private var wasOnline: Bool?
    public init(onRestored: @escaping @Sendable () -> Void) {
        monitor.pathUpdateHandler={ [weak self] path in
            guard let self else { return }
            self.lock.lock()
            let online=path.status == .satisfied
            let restored=self.wasOnline == false && online
            self.wasOnline=online
            self.lock.unlock()
            if restored { onRestored() }
        }
        monitor.start(queue:DispatchQueue(label:"lingoholism.sync.connectivity"))
    }
    deinit { monitor.cancel() }
}
