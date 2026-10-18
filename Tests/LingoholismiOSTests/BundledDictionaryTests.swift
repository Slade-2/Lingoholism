import XCTest
import LingoCore

final class BundledDictionaryTests: XCTestCase {
    func testShippingBundleContainsReadOnlyECDICT() async throws {
        let url=try XCTUnwrap(Bundle.main.url(forResource:"ecdict",withExtension:"sqlite"))
        let worker=DictionaryWorker(url:url)
        let definition=try await worker.lookup("ran")
        XCTAssertEqual(definition?.word,"run");XCTAssertFalse(definition?.chinese.isEmpty ?? true)
        let readOnly=try SQLiteDatabase(url:url,readOnly:true)
        XCTAssertThrowsError(try readOnly.execute("CREATE TABLE must_not_write (value TEXT)"))
        XCTAssertNotNil(Bundle.main.url(forResource:"ECDICT-LICENSE",withExtension:"txt"))
    }
}
