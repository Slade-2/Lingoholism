import XCTest
import Security
@testable import LingoCore

final class KeychainTests: XCTestCase {
    func testKeychainRoundTripSeparateFromUserCredentials() throws {
        let service="com.slade2.lingoholism.test.\(UUID().uuidString)"
        defer { SecItemDelete([kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:service] as CFDictionary) }
        let first=KeychainStore(service:service)
        XCTAssertTrue(try first.load().accessKeyID.isEmpty)
        try first.save(ServiceSecrets(accessKeyID:"TESTONLY-NOT-A-REAL-KEY",secretAccessKey:"TESTONLY-NOT-A-REAL-SECRET",deepSeekKey:"TESTONLY-NOT-A-REAL-API-KEY"))
        let reopened=KeychainStore(service:service)
        XCTAssertEqual(try reopened.load().secretAccessKey,"TESTONLY-NOT-A-REAL-SECRET")
        var update=try reopened.load();update.deepSeekKey=""
        try reopened.save(update)
        XCTAssertTrue(try first.load().deepSeekKey.isEmpty)
        XCTAssertEqual(try first.load().accessKeyID,"TESTONLY-NOT-A-REAL-KEY")
    }
}
