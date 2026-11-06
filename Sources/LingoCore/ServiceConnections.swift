import Foundation
import CryptoKit
import Security

public struct ServiceSecrets: Codable {
    public var accessKeyID: String
    public var secretAccessKey: String
    public var deepSeekKey: String
    public init(accessKeyID: String = "", secretAccessKey: String = "", deepSeekKey: String = "") {
        self.accessKeyID=accessKeyID; self.secretAccessKey=secretAccessKey; self.deepSeekKey=deepSeekKey
    }
}
public final class KeychainStore {
    private let service: String
    public init(service: String = "com.slade2.lingoholism.mac.v1") { self.service=service }
    private var query: [String: Any] { [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:service,kSecAttrAccount as String:"service-keys"] }
    public func load(allowInteraction: Bool = true) throws -> ServiceSecrets {
        var q=query; if !allowInteraction { q[kSecUseAuthenticationUI as String]=kSecUseAuthenticationUIFail }; q[kSecReturnData as String]=true; q[kSecMatchLimit as String]=kSecMatchLimitOne
        var value: CFTypeRef?
        let status=SecItemCopyMatching(q as CFDictionary,&value)
        if status == errSecItemNotFound { return ServiceSecrets() }
        guard status == errSecSuccess, let data=value as? Data else { throw LingoError.message("无法读取 Keychain，请允许此 App 访问其保存的密钥。") }
        return try JSONDecoder().decode(ServiceSecrets.self,from:data)
    }
    public func save(_ secrets: ServiceSecrets) throws {
        let data=try JSONEncoder().encode(secrets)
        var status=SecItemUpdate(query as CFDictionary,[kSecValueData as String:data] as CFDictionary)
        if status == errSecItemNotFound {
            var q=query; q[kSecValueData as String]=data
            q[kSecAttrAccessible as String]=kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            status=SecItemAdd(q as CFDictionary,nil)
        }
        guard status == errSecSuccess else { throw LingoError.message("密钥未保存：Keychain 拒绝写入，请重试。") }
    }
}

/// Redirects are disabled, preventing credentials / signed URLs from escaping the chosen host.
private final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}
public struct NetworkFailure: LocalizedError {
    public let status: Int
    public var errorDescription: String? { "服务拒绝访问（HTTP \(status)），请检查密钥和权限。" }
}
public enum PrivateNetwork {
    public static func get(_ url: URL, bearer: String? = nil, body: Data? = nil) async throws -> Data {
        let configuration=URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest=20
        configuration.timeoutIntervalForResource=30
        configuration.httpShouldSetCookies=false
        configuration.urlCache=nil
        let session=URLSession(configuration:configuration,delegate:NoRedirect(),delegateQueue:nil)
        defer { session.invalidateAndCancel() }
        var request=URLRequest(url:url); request.httpMethod=body == nil ? "GET" : "POST"; request.httpBody=body
        if body != nil { request.setValue("application/json",forHTTPHeaderField:"Content-Type") }
        if let bearer { request.setValue("Bearer \(bearer)",forHTTPHeaderField:"Authorization") }
        do {
            let (data,response)=try await session.data(for:request)
            guard let http=response as? HTTPURLResponse else { throw LingoError.message("服务没有返回有效响应，请重试。") }
            switch http.statusCode {
            case 200..<300: return data
            case 401,403: throw NetworkFailure(status:http.statusCode)
            case 404: throw LingoError.message("未找到 library.json 或服务地址，请检查配置。")
            case 300..<400: throw LingoError.message("服务返回重定向；为保护密钥，请直接配置最终 HTTPS 地址。")
            default: throw LingoError.message("服务暂时不可用（HTTP \(http.statusCode)），请稍后重试。")
            }
        } catch let error as NetworkFailure { throw error }
        catch let error as LingoError { throw error }
        catch let error as URLError where body != nil { throw error }
        catch { throw LingoError.message("网络连接失败，请检查网络后重试。") }
    }
}
public struct R2Configuration {
    public var endpoint: String
    public var bucket: String
    public init(endpoint: String, bucket: String) { self.endpoint=endpoint; self.bucket=bucket }
    public func validatedEndpoint() throws -> URL {
        guard let url=URL(string:endpoint.trimmingCharacters(in:.whitespacesAndNewlines)),url.scheme == "https",url.host != nil,url.user == nil,url.password == nil,url.query == nil,url.fragment == nil,(url.path.isEmpty || url.path == "/"),!bucket.isEmpty,!bucket.contains("/"),!bucket.contains("..") else {
            throw LingoError.message("请输入 HTTPS Endpoint（不含路径、密钥或查询参数）和有效桶名。")
        }
        return url
    }
}
/// Read-only SigV4 signer: deliberately exposes GET only, no write methods.
public enum R2Signer {
    private static func encode(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters:CharacterSet(charactersIn:"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.~"))! }
    private static func sha(_ text: String) -> String { SHA256.hash(data:Data(text.utf8)).map { String(format:"%02x",$0) }.joined() }
    private static func hmac(_ key: Data,_ text: String) -> Data { Data(HMAC<SHA256>.authenticationCode(for:Data(text.utf8),using:SymmetricKey(data:key))) }
    public static func signedGET(configuration: R2Configuration, secrets: ServiceSecrets, key: String, date: Date = Date(), expires: Int = 900) throws -> URL {
        try signedURL(configuration:configuration,secrets:secrets,key:key,method:"GET",date:date,expires:expires)
    }
    /// The only write signer in the app is restricted to the sync/ prefix.
    public static func signedSyncPUT(configuration: R2Configuration, secrets: ServiceSecrets, key: String, date: Date = Date()) throws -> URL {
        guard key.hasPrefix("sync/"),key.count>5,!key.contains("..") else { throw LingoError.message("同步写入路径必须位于 sync/。") }
        return try signedURL(configuration:configuration,secrets:secrets,key:key,method:"PUT",date:date,expires:900)
    }
    private static func signedURL(configuration: R2Configuration, secrets: ServiceSecrets, key: String, method: String, date: Date, expires: Int) throws -> URL {
        let endpoint=try configuration.validatedEndpoint()
        guard !secrets.accessKeyID.isEmpty,!secrets.secretAccessKey.isEmpty else { throw LingoError.message("请先在 Keychain 保存 R2 Access Key ID 和 Secret Access Key。") }
        guard (1...604800).contains(expires),!key.isEmpty else { throw LingoError.message("签名参数无效。") }
        let formatter=DateFormatter(); formatter.locale=Locale(identifier:"en_US_POSIX"); formatter.timeZone=TimeZone(secondsFromGMT:0); formatter.dateFormat="yyyyMMdd'T'HHmmss'Z'"
        let timestamp=formatter.string(from:date),day=String(timestamp.prefix(8))
        let scope="\(day)/auto/s3/aws4_request"
        let host=endpoint.host!.lowercased() + (endpoint.port.map { ":\($0)" } ?? "")
        let path="/" + ([configuration.bucket]+key.components(separatedBy:"/")).map(encode).joined(separator:"/")
        let params=["X-Amz-Algorithm":"AWS4-HMAC-SHA256","X-Amz-Credential":"\(secrets.accessKeyID)/\(scope)","X-Amz-Date":timestamp,"X-Amz-Expires":String(expires),"X-Amz-SignedHeaders":"host"]
        let query=params.map { (encode($0.key),encode($0.value)) }.sorted { $0.0 < $1.0 }.map { "\($0.0)=\($0.1)" }.joined(separator:"&")
        let canonical="\(method)\n\(path)\n\(query)\nhost:\(host)\n\nhost\nUNSIGNED-PAYLOAD"
        let stringToSign="AWS4-HMAC-SHA256\n\(timestamp)\n\(scope)\n\(sha(canonical))"
        let signing=hmac(hmac(hmac(hmac(Data(("AWS4"+secrets.secretAccessKey).utf8),day),"auto"),"s3"),"aws4_request")
        let signature=hmac(signing,stringToSign).map { String(format:"%02x",$0) }.joined()
        guard let result=URL(string:"https://\(host)\(path)?\(query)&X-Amz-Signature=\(signature)") else { throw LingoError.message("无法创建内容访问地址，请检查配置。") }
        return result
    }
}
public struct R2Connection: ContentSource {
    public let configuration: R2Configuration
    public let secrets: ServiceSecrets
    public init(configuration: R2Configuration,secrets: ServiceSecrets) { self.configuration=configuration; self.secrets=secrets }
    public func fetchIndex() async throws -> LibraryIndex {
        let data=try await resource(key:"library.json")
        do { return try LibraryIndex.decode(data) }
        catch let error as LingoError { throw error }
        catch { throw LingoError.message("library.json 格式不正确，请在 R2-Tools 中检查索引。") }
    }
}
public enum DeepSeekConnection {
    public static let model="deepseek-flash"
    public static func test(apiKey: String) async throws -> Int {
        guard !apiKey.isEmpty else { throw LingoError.message("请先在 Keychain 保存 DeepSeek API Key。") }
        let data=try await PrivateNetwork.get(URL(string:"https://api.deepseek.com/models")!,bearer:apiKey)
        struct Models: Decodable { struct Model: Decodable { let id: String }; let data: [Model] }
        guard let response=try? JSONDecoder().decode(Models.self,from:data) else { throw LingoError.message("DeepSeek 返回的模型列表格式无法识别。") }
        guard response.data.contains(where: { $0.id == model }) else { throw LingoError.message("密钥有效，但服务未提供 deepseek-flash；请检查账号权限。") }
        return response.data.count
    }
}

/// Classic login Keychain may wait for system authorization even with UI disabled.
/// Bound the caller's wait and keep at most one system read in flight.
public enum KeychainReader {
    private static let lock=NSLock()
    private static var busy=false
    public static func load() async throws -> ServiceSecrets {
        try await withCheckedThrowingContinuation { continuation in
            lock.lock()
            if busy { lock.unlock();continuation.resume(throwing:LingoError.message("Keychain 正在等待系统授权，请完成授权后重试。"));return }
            busy=true;lock.unlock()
            let completion=KeychainCompletion(continuation)
            DispatchQueue.global().async {
                let result=Result { try KeychainStore().load(allowInteraction:false) }
                lock.lock();busy=false;lock.unlock()
                completion.finish(result)
            }
            DispatchQueue.global().asyncAfter(deadline:.now()+8) {
                completion.finish(.failure(LingoError.message("Keychain 授权等待超时，请允许 App 访问其密钥后重试。")))
            }
        }
    }
}
private final class KeychainCompletion: @unchecked Sendable {
    private let lock=NSLock()
    private var continuation: CheckedContinuation<ServiceSecrets,Error>?
    init(_ continuation: CheckedContinuation<ServiceSecrets,Error>) { self.continuation=continuation }
    func finish(_ result: Result<ServiceSecrets,Error>) {
        lock.lock();let pending=continuation;continuation=nil;lock.unlock()
        pending?.resume(with:result)
    }
}
