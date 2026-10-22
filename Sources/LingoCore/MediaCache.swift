import Foundation
import CryptoKit

/// Media bytes live separately from IndexCache. Keys never contain signed URLs or credentials.
public final class MediaCache: @unchecked Sendable {
    public struct Handle: Hashable {
        public let key: String
        fileprivate let lease: UUID
    }
    public struct State: Codable {
        public var mediaID: String
        public var version: String
        public var length: Int64?
        public var etag: String?
        public var contentType: String?
        public var lastPlayed: Date
        public var fileExtension: String { ext }
        fileprivate var ext: String
        fileprivate var lease: UUID
    }
    public static let defaultLimit: Int64=2*1024*1024*1024
    public let directory: URL
    private let lock=NSRecursiveLock()
    private var records: [String:State]=[:]
    private var byteCounts: [String:Int64]=[:]
    private var usedBytes: Int64=0
    private var readers: [String:FileHandle]=[:]
    private var writers: [String:FileHandle]=[:]
    private var pinned: Set<Handle>=[]
    private var limit: Int64
    public init(directory: URL,limit: Int64=MediaCache.defaultLimit) throws {
        self.directory=directory;self.limit=max(0,limit)
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        for url in try FileManager.default.contentsOfDirectory(at:directory,includingPropertiesForKeys:nil) where url.pathExtension == "json" {
            if let state=try? JSONDecoder().decode(State.self,from:Data(contentsOf:url)) { records[url.deletingPathExtension().lastPathComponent]=state }
        }
        for key in records.keys { refreshSize(key) }
        try evict()
    }
    deinit { for input in readers.values { try? input.close() };for output in writers.values { try? output.close() } }
    public static func key(mediaID: String) -> String { SHA256.hash(data:Data(mediaID.utf8)).map { String(format:"%02x",$0) }.joined() }
    public var capacity: Int64 { lock.lock();defer { lock.unlock() };return limit }
    public var usage: Int64 { lock.lock();defer { lock.unlock() };return usedBytes }
    public func setCapacity(_ value: Int64) throws { lock.lock();defer { lock.unlock() };limit=max(0,value);try evict() }
    public func open(mediaID: String,version: String,fileExtension: String,now: Date=Date()) throws -> Handle {
        lock.lock();defer { lock.unlock() }
        let key=Self.key(mediaID:mediaID)
        if let state=records[key],state.version != version { try remove(key) }
        if records[key] == nil {
            let ext=fileExtension.allSatisfy({$0.isASCII && ($0.isLetter || $0.isNumber)}) && !fileExtension.isEmpty ? fileExtension : "media"
            records[key]=State(mediaID:mediaID,version:version,lastPlayed:now,ext:ext,lease:UUID())
        }
        refreshSize(key)
        records[key]?.lastPlayed=now;try persist(key)
        return Handle(key:key,lease:records[key]!.lease)
    }
    public func discard(_ handle: Handle) throws { lock.lock();defer { lock.unlock() };if valid(handle) { try remove(handle.key) } }
    public func pin(_ handle: Handle) { lock.lock();defer { lock.unlock() };if valid(handle) { pinned.insert(handle) } }
    public func unpin(_ handle: Handle) { lock.lock();defer { lock.unlock() };pinned.remove(handle);if valid(handle) { closeFiles(handle.key) };try? evict() }
    public func state(_ handle: Handle) -> State? { lock.lock();defer { lock.unlock() };return valid(handle) ? records[handle.key] : nil }
    public func received(_ handle: Handle) -> Int64 { lock.lock();defer { lock.unlock() };return valid(handle) ? size(handle.key) : 0 }
    public func completedURL(_ handle: Handle) -> URL? {
        lock.lock();defer { lock.unlock() }
        guard valid(handle),let total=records[handle.key]?.length,total>0,size(handle.key) == total else { return nil }
        return file(handle.key)
    }
    /// A 200 response resets a partial file; 206 must start at the requested byte.
    public func accept(_ handle: Handle,status: Int,start: Int64,total: Int64,etag: String?,contentType: String?) throws {
        lock.lock();defer { lock.unlock() }
        guard valid(handle) else { return }
        guard total>0,(status == 200 && start == 0) || (status == 206 && start == size(handle.key)) else { throw LingoError.message("媒体续传响应无效。") }
        if status == 200 || (records[handle.key]?.etag != nil && etag != records[handle.key]?.etag) {
            if status == 206 { throw LingoError.message("媒体已变化，请重新打开。") }
            closeFiles(handle.key)
            let url=file(handle.key)
            if FileManager.default.fileExists(atPath:url.path) { try FileManager.default.removeItem(at:url) }
            setSize(handle.key,0)
        }
        records[handle.key]?.length=total;records[handle.key]?.etag=etag;records[handle.key]?.contentType=contentType;try persist(handle.key)
    }
    /// Only a contiguous prefix is persisted. Random seeks stream separately without holes.
    public func write(_ data: Data,at offset: Int64,to handle: Handle) throws {
        lock.lock();defer { lock.unlock() }
        guard valid(handle) else { return }
        let count=size(handle.key)
        guard offset<=count,offset+Int64(data.count)>count else { return }
        let suffix=data.dropFirst(Int(count-offset))
        // Oversized active media keeps streaming, while disk use stays within the configured cap.
        guard count+Int64(suffix.count)<=limit else { return }
        let output: FileHandle
        if let existing=writers[handle.key] { output=existing }
        else {
            let url=file(handle.key)
            if !FileManager.default.fileExists(atPath:url.path) { _=FileManager.default.createFile(atPath:url.path,contents:nil) }
            output=try FileHandle(forWritingTo:url);writers[handle.key]=output
        }
        try output.seek(toOffset:UInt64(count));try output.write(contentsOf:suffix)
        setSize(handle.key,count+Int64(suffix.count))
        try evict()
    }
    public func read(_ handle: Handle,offset: Int64,count: Int) throws -> Data {
        lock.lock();defer { lock.unlock() }
        guard valid(handle),offset>=0,offset<size(handle.key),count>0 else { return Data() }
        let input: FileHandle
        if let existing=readers[handle.key] { input=existing }
        else { input=try FileHandle(forReadingFrom:file(handle.key));readers[handle.key]=input }
        try input.seek(toOffset:UInt64(offset));return try input.read(upToCount:count) ?? Data()
    }
    /// Invalidate leases first: an in-flight stream cannot recreate a cleared file.
    public func clear() throws {
        lock.lock();defer { lock.unlock() }
        for key in Array(records.keys) { try remove(key) };pinned=[]
    }
    private func valid(_ handle: Handle) -> Bool { records[handle.key]?.lease == handle.lease }
    private func file(_ key: String) -> URL { directory.appendingPathComponent(key+"."+(records[key]?.ext ?? "media")) }
    private func size(_ key: String) -> Int64 { byteCounts[key] ?? 0 }
    private func setSize(_ key: String,_ value: Int64) { usedBytes+=value-size(key);byteCounts[key]=value }
    /// Filesystem reconciliation happens on initialization/open, never per read or packet.
    private func refreshSize(_ key: String) {
        let actual=(try? FileManager.default.attributesOfItem(atPath:file(key).path)[.size] as? NSNumber)?.int64Value ?? 0
        if actual != size(key) { closeFiles(key) };setSize(key,actual)
    }
    private func closeFiles(_ key: String) { try? readers.removeValue(forKey:key)?.close();try? writers.removeValue(forKey:key)?.close() }
    private func persist(_ key: String) throws { try JSONEncoder().encode(records[key]!).write(to:directory.appendingPathComponent(key+".json"),options:.atomic) }
    private func remove(_ key: String) throws {
        closeFiles(key)
        let url=file(key)
        if FileManager.default.fileExists(atPath:url.path) { try FileManager.default.removeItem(at:url) }
        let metadata=directory.appendingPathComponent(key+".json")
        if FileManager.default.fileExists(atPath:metadata.path) { try FileManager.default.removeItem(at:metadata) }
        setSize(key,0);byteCounts[key]=nil;records[key]=nil
    }
    private func evict() throws {
        guard usedBytes>limit else { return }
        for key in records.keys.sorted(by:{records[$0]!.lastPlayed<records[$1]!.lastPlayed}) where usage>limit && !pinned.contains(where:{$0.key == key && $0.lease == records[key]?.lease}) { try remove(key) }
    }
}
