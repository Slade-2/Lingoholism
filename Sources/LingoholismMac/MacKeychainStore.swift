import Foundation
import Security
import LingoCore

@objc(LingoholismSecretService) protocol SecretServiceProtocol {
    func read(_ interaction: Bool,reply: @escaping (Data?,Int32) -> Void)
    func write(_ data: Data,reply: @escaping (Int32) -> Void)
}
/// A fixed-code XPC service owns the classic Keychain partition; App rebuilds keep a pinned peer requirement.
final class MacKeychainStore {
    static let serviceID="com.slade2.lingoholism.keychain"
    static let requirement="identifier \"com.slade2.lingoholism.keychain\" and certificate leaf = H\"0EEE41C8B2328176C2A3AE2A1E805F97BD274857\""
    private func connection() -> NSXPCConnection {
        let connection=NSXPCConnection(serviceName:Self.serviceID)
        connection.setCodeSigningRequirement(Self.requirement)
        connection.remoteObjectInterface=NSXPCInterface(with:SecretServiceProtocol.self)
        connection.resume();return connection
    }
    func readStatus(allowInteraction: Bool=false) -> (Data?,OSStatus) {
        let connection=connection();defer { connection.invalidate() }
        var result:Data?,status:OSStatus=errSecNotAvailable
        let proxy=connection.synchronousRemoteObjectProxyWithErrorHandler { _ in } as? SecretServiceProtocol
        proxy?.read(allowInteraction) { data,code in result=data;status=code }
        return (result,status)
    }
    private static let readSession=MacKeychainReadSession()
    func load(allowInteraction: Bool=true) throws -> ServiceSecrets {
        #if LINGO_VISUAL_QA
        let mayAuthorize=false
        #else
        let mayAuthorize=allowInteraction
        #endif
        let (data,status)=mayAuthorize ? Self.readSession.read(using:{ self.readStatus(allowInteraction:$0) }) : readStatus()
        if status==errSecItemNotFound { return ServiceSecrets() }
        guard status==errSecSuccess,let data else { throw LingoError.message("钥匙串读取失败（\(status)）；请在首次读取的系统弹窗中选择“始终允许”，取消后可下次启动再试。") }
        return try JSONDecoder().decode(ServiceSecrets.self,from:data)
    }
    func save(_ secrets: ServiceSecrets) throws {
        let data=try JSONEncoder().encode(secrets),connection=connection();defer { connection.invalidate() }
        var status:OSStatus=errSecNotAvailable
        let proxy=connection.synchronousRemoteObjectProxyWithErrorHandler { _ in } as? SecretServiceProtocol
        proxy?.write(data) { status=$0 }
        guard status==errSecSuccess else { throw LingoError.message("密钥未保存：请完成系统钥匙串授权后重试。") }
    }
    static func loadAsync() async throws -> ServiceSecrets {
        try await Task.detached { try MacKeychainStore().load() }.value
    }
    static func diagnostic(direct: Bool=false) {
        let data:Data?,status:OSStatus
        if direct {
            var previous:DarwinBoolean=true
            let readStatus=SecKeychainGetUserInteractionAllowed(&previous)
            let uiStatus=SecKeychainSetUserInteractionAllowed(false)
            defer { if readStatus==errSecSuccess { SecKeychainSetUserInteractionAllowed(previous.boolValue) } }
            let q:[String:Any]=[kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:"com.slade2.lingoholism.mac.v1",kSecAttrAccount as String:"service-keys",kSecReturnData as String:true,kSecUseAuthenticationUI as String:kSecUseAuthenticationUIFail]
            var result:CFTypeRef?;status=uiStatus==errSecSuccess ? SecItemCopyMatching(q as CFDictionary,&result) : uiStatus;data=result as? Data
        } else { (data,status)=MacKeychainStore().readStatus() }
        let decoded=data.flatMap { try? JSONDecoder().decode(ServiceSecrets.self,from:$0) }
        var output:[String:Any]=["mode":direct ? "legacy-direct" : "pinned-xpc","authenticationUI":"forbidden","status":status]
        output["R2AccessPresent"]=decoded.map { !$0.accessKeyID.isEmpty } as Any? ?? NSNull()
        output["R2SecretPresent"]=decoded.map { !$0.secretAccessKey.isEmpty } as Any? ?? NSNull()
        output["DeepSeekPresent"]=decoded.map { !$0.deepSeekKey.isEmpty } as Any? ?? NSNull()
        if let encoded=try? JSONSerialization.data(withJSONObject:output,options:[.sortedKeys]),let text=String(data:encoded,encoding:.utf8) { print(text) }
    }
}

/// One authorization opportunity per process, shared by concurrent R2/AI callers.
/// Successful stored authorization is always checked silently before considering UI.
final class MacKeychainReadSession {
    private let lock=NSLock()
    private var authorizationAttempted=false
    func read(using query: (Bool) -> (Data?,OSStatus)) -> (Data?,OSStatus) {
        lock.lock();defer { lock.unlock() }
        let result=query(false)
        guard [errSecAuthFailed,errSecInteractionNotAllowed,errSecInteractionRequired].contains(result.1),!authorizationAttempted else { return result }
        authorizationAttempted=true
        return query(true)
    }
}
