import Foundation
import Security

@objc(LingoholismSecretService) protocol SecretServiceProtocol {
    func read(_ interaction: Bool,reply: @escaping (Data?,Int32) -> Void)
    func write(_ data: Data,reply: @escaping (Int32) -> Void)
}
final class SecretService: NSObject,SecretServiceProtocol,NSXPCListenerDelegate {
    private let keychainLock=NSLock()
    private let query:[String:Any]=[kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:"com.slade2.lingoholism.mac.v1",kSecAttrAccount as String:"service-keys"]
    func listener(_ listener: NSXPCListener,shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        // Check the peer on every message using the OS audit identity, never a PID or a caller-supplied path.
        connection.setCodeSigningRequirement("identifier \"com.slade2.lingoholism.mac.v1\" and certificate leaf = H\"0EEE41C8B2328176C2A3AE2A1E805F97BD274857\"")
        connection.exportedInterface=NSXPCInterface(with:SecretServiceProtocol.self)
        connection.exportedObject=self;connection.resume();return true
    }
    func read(_ interaction: Bool,reply: @escaping (Data?,Int32) -> Void) {
        keychainLock.lock();defer { SecKeychainSetUserInteractionAllowed(false);keychainLock.unlock() }
        let interactionStatus=SecKeychainSetUserInteractionAllowed(interaction)
        guard interactionStatus==errSecSuccess else { reply(nil,interactionStatus);return }
        var q=query;q[kSecReturnData as String]=true;q[kSecMatchLimit as String]=kSecMatchLimitOne
        q[kSecUseAuthenticationUI as String]=interaction ? kSecUseAuthenticationUIAllow : kSecUseAuthenticationUIFail
        var result:CFTypeRef?;let status=SecItemCopyMatching(q as CFDictionary,&result)
        reply(result as? Data,status)
    }
    func write(_ data: Data,reply: @escaping (Int32) -> Void) {
        keychainLock.lock();defer { keychainLock.unlock() }
        let interactionStatus=SecKeychainSetUserInteractionAllowed(false)
        guard interactionStatus==errSecSuccess else { reply(interactionStatus);return }
        // Preserve the existing account, ACL and device-only protection; never recreate an existing item.
        var status=SecItemUpdate(query as CFDictionary,[kSecValueData as String:data] as CFDictionary)
        if status==errSecItemNotFound {
            var q=query;q[kSecValueData as String]=data;q[kSecAttrAccessible as String]=kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            status=SecItemAdd(q as CFDictionary,nil)
        }
        reply(status)
    }
}
// SecItem's UI flags alone do not suppress prompts from the file-based Keychain shim.
SecKeychainSetUserInteractionAllowed(false)
let delegate=SecretService(),listener=NSXPCListener.service()
listener.delegate=delegate;listener.resume()
