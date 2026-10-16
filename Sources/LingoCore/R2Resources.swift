import Foundation

public extension R2Connection {
    /// The signed URL exists only in memory. A forbidden response gets one newly signed retry.
    func resource(key: String) async throws -> Data {
        for attempt in 0...1 {
            do { return try await PrivateNetwork.get(R2Signer.signedGET(configuration:configuration,secrets:secrets,key:key)) }
            catch let error as NetworkFailure where error.status == 403 && attempt == 0 { continue }
        }
        throw LingoError.message("资源访问失败，请刷新重试。")
    }
    func cachedResource(cache: IndexCache,id: String,key: String,updatedAt: String) async throws -> URL {
        let destination=cache.resourceURL(identity:IndexCache.identity(configuration),id:id,key:key,updatedAt:updatedAt)
        if FileManager.default.fileExists(atPath:destination.path) { return destination }
        let data=try await resource(key:key)
        try data.write(to:destination,options:.atomic)
        return destination
    }
}
