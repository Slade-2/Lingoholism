import XCTest
import Security
@testable import LingoCore

final class FoundationTests: XCTestCase {
    private func temporaryDirectory() throws -> URL {
        let url=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:url,withIntermediateDirectories:true)
        addTeardownBlock { try? FileManager.default.removeItem(at:url) }
        return url
    }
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
    func testLibraryDecodeOptionalSubtitlesAndHonestMetadata() throws {
        let data=Data(#"{"version":1,"updated_at":"2026-10-15T00:00:00Z","items":[{"id":"fixture-a","title":"Audio fixture","type":"audio","media_key":"audio/a.m4a","size_bytes":123,"added_at":"2026-10-15T00:00:00Z"}]}"#.utf8)
        let index=try LibraryIndex.decode(data)
        XCTAssertEqual(index.items.count,1)
        XCTAssertEqual(index.items[0].type,.audio)
        XCTAssertNil(index.items[0].subtitleZHKey)
        XCTAssertNil(index.items[0].coverKey)
    }
    func testLibraryRejectsUnsupportedVersionAndType() throws {
        XCTAssertThrowsError(try LibraryIndex.decode(Data(#"{"version":2,"updated_at":"x","items":[]}"#.utf8)))
        XCTAssertThrowsError(try LibraryIndex.decode(Data(#"{"version":1,"updated_at":"x","items":[{"id":"x","title":"x","type":"rss","media_key":"x","size_bytes":0,"added_at":"x"}]}"#.utf8)))
    }
    func testLibraryDuplicateIDsRejected() throws {
        let item=#"{"id":"x","title":"x","type":"video","media_key":"x","size_bytes":0,"added_at":"x"}"#
        XCTAssertThrowsError(try LibraryIndex.decode(Data("{\"version\":1,\"updated_at\":\"x\",\"items\":[\(item),\(item)]}".utf8)))
    }
    func testUserDatabaseSchemaPersistenceAndNoSecrets() throws {
        let path=try temporaryDirectory().appendingPathComponent("user.sqlite")
        do {
            let store=try UserStore(url:path)
            try store.setSetting("r2.endpoint",value:"https://example.invalid")
            try store.setSetting("subtitle.en",value:"false")
            try store.setSetting("subtitle.en",value:"true")
            XCTAssertThrowsError(try store.setSetting("deepseek.apiKey",value:"test-value"))
            XCTAssertEqual(try store.counts().words,0)
            XCTAssertEqual(try store.counts().due,0)
        }
        let reopened=try UserStore(url:path)
        XCTAssertEqual(try reopened.setting("subtitle.en"),"true")
        XCTAssertEqual(try reopened.setting("r2.endpoint"),"https://example.invalid")
        let db=try SQLiteDatabase(url:path)
        let tables=try db.rows("SELECT name FROM sqlite_master WHERE type='table'").compactMap { $0["name"] }
        for table in ["local_media","playback_progress","playback_daily","vocabulary","ai_cache","notes","settings"] {
            XCTAssertTrue(tables.contains(table))
            let columns=try db.rows("PRAGMA table_info(\(table))").compactMap { $0["name"] }
            for field in ["id","created_at","updated_at"] { XCTAssertTrue(columns.contains(field)) }
        }
        XCTAssertEqual(try db.rows("SELECT * FROM settings WHERE key='subtitle.en'").count,1)
        let row=try XCTUnwrap(db.rows("SELECT * FROM settings").first)
        XCTAssertNotNil(UUID(uuidString:try XCTUnwrap(row["id"])))
        XCTAssertThrowsError(try db.execute("INSERT INTO settings (id,created_at,updated_at,key,value) VALUES ('bad','x','x','x','x')"))
    }
    func testSQLiteBoundValuesAndRollback() throws {
        let db=try SQLiteDatabase(url:temporaryDirectory().appendingPathComponent("test.sqlite"))
        try db.execute("CREATE TABLE x (name TEXT)")
        try db.execute("INSERT INTO x VALUES (?)",["it's'; DROP TABLE x; --"])
        XCTAssertEqual(try db.rows("SELECT * FROM x").first?["name"],"it's'; DROP TABLE x; --")
        XCTAssertThrowsError(try db.transaction { try db.execute("INSERT INTO x VALUES (?)",["rollback"]); throw LingoError.message("fixture failure") })
        XCTAssertEqual(try db.rows("SELECT * FROM x").count,1)
    }
    func testDailyAggregationAndEmptyStatistics() throws {
        let path=try temporaryDirectory().appendingPathComponent("user.sqlite")
        let store=try UserStore(url:path)
        let db=try SQLiteDatabase(url:path)
        for seconds in [60,90] {
            try db.execute("INSERT INTO playback_daily (id,created_at,updated_at,media_id,day,seconds) VALUES (?,?,?,?,?,?)",[UUID().uuidString,"2026-10-15T00:00:00Z","2026-10-15T00:00:00Z",UUID().uuidString,"2026-10-15",String(seconds)])
        }
        XCTAssertEqual(try store.dailySeconds()["2026-10-15"],150)
        var calendar=Calendar(identifier:.iso8601);calendar.timeZone=TimeZone(secondsFromGMT:0)!
        let now=ISO8601DateFormatter().date(from:"2026-10-15T12:00:00Z")!
        let stats=LearningStatistics(daily:["2026-10-15":150,"2026-10-14":60,"2026-10-13":120,"2026-10-11":900],now:now,calendar:calendar)
        XCTAssertEqual(stats.weekSeconds,330)
        XCTAssertEqual(stats.streak,3)
        XCTAssertEqual(stats.lastSevenDays,[0,0,900,0,120,60,150])
        XCTAssertEqual(LearningStatistics(daily:[:],now:now,calendar:calendar).streak,0)
        XCTAssertEqual(LearningStatistics(daily:["2026-10-14":60],now:now,calendar:calendar).streak,1)
    }
    func testDictionaryDirectInflectionsAndLongestPhrase() throws {
        let root=URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let url=root.appendingPathComponent("DictionaryData/ecdict.sqlite")
        XCTAssertTrue(FileManager.default.fileExists(atPath:url.path),"Run python3 Tools/build_dictionary.py before tests")
        let dictionary=try DictionaryService(url:url)
        XCTAssertEqual(try dictionary.lookup("run")?.word,"run")
        XCTAssertTrue(try XCTUnwrap(dictionary.lookup("run")).partOfSpeech.contains("n"))
        XCTAssertEqual(try dictionary.lookup("baby")?.partOfSpeech,"n")
        XCTAssertEqual(try dictionary.lookup("Ran,")?.word,"run")
        XCTAssertEqual(try dictionary.lookup("babies")?.word,"baby")
        XCTAssertEqual(try dictionary.lookup(tokens:["We","figure","out","why."],at:1)?.word,"figure out")
        XCTAssertEqual(try dictionary.lookup(tokens:["We","figure","out","why."],at:2)?.word,"figure out")
        XCTAssertNil(try dictionary.lookup("zzzznonexistentfixturezzzz"))
        XCTAssertFalse(try XCTUnwrap(dictionary.lookup("run")).chinese.isEmpty)
        let readonly=try SQLiteDatabase(url:url,readOnly:true)
        XCTAssertThrowsError(try readonly.execute("CREATE TABLE should_fail (a TEXT)"))
        print("ECDICT proof: run -> run; ran -> run; babies -> baby; figure out -> figure out; read-only write rejected")
    }
    func testSRTBOMMultilineVariantsAndMissingChinese() {
        let text="\u{feff}1\r\n00:00:01,250 --> 00:00:03,000\r\nHello\r\nworld.\r\n\r\n2\r\n00:04.5 --> 00:06.000\r\nOnly English.\r\n"
        let cues=SRTParser.parse(text)
        XCTAssertEqual(cues.count,2)
        XCTAssertEqual(cues[0].startMs,1250)
        XCTAssertEqual(cues[0].text,"Hello\nworld.")
        XCTAssertEqual(cues[1].startMs,4500)
        XCTAssertEqual(cues[1].text,"Only English.")
        XCTAssertTrue(SRTParser.parse("1\ninvalid --> nope\nBad\n\n2\n00:05,000 --> 00:01,000\nReverse").isEmpty)
    }
    func testR2OnlyHTTPSNoEmbeddedCredentialsOrQuery() {
        for endpoint in ["http://example.invalid","https://key:secret@example.invalid","https://example.invalid/path","https://example.invalid?key=bad"] {
            XCTAssertThrowsError(try R2Configuration(endpoint:endpoint,bucket:"media").validatedEndpoint())
        }
        XCTAssertThrowsError(try R2Signer.signedGET(configuration:R2Configuration(endpoint:"https://example.invalid",bucket:"media"),secrets:ServiceSecrets(),key:"library.json"))
    }
    func testR2SignerDeterministicEncodingAndExpiry() throws {
        let date=ISO8601DateFormatter().date(from:"2026-10-15T12:00:00Z")!
        let c=R2Configuration(endpoint:"https://example.invalid",bucket:"media")
        let s=ServiceSecrets(accessKeyID:"TESTONLY",secretAccessKey:"TESTONLY")
        let url=try R2Signer.signedGET(configuration:c,secrets:s,key:"video/a b+中.mp4",date:date)
        let components=try XCTUnwrap(URLComponents(url:url,resolvingAgainstBaseURL:false))
        XCTAssertEqual(components.percentEncodedPath,"/media/video/a%20b%2B%E4%B8%AD.mp4")
        let query=Dictionary(uniqueKeysWithValues:components.queryItems!.map { ($0.name,$0.value ?? "") })
        XCTAssertEqual(query["X-Amz-Signature"],"b22d2867ab66f6377322a4ebe45112b5c95351bc0cbc6839674ca61423a5135f")
        XCTAssertEqual(query["X-Amz-Date"],"20261015T120000Z")
        XCTAssertEqual(query["X-Amz-Expires"],"900")
        XCTAssertEqual(query["X-Amz-Credential"],"TESTONLY/20261015/auto/s3/aws4_request")
        XCTAssertEqual(url,try R2Signer.signedGET(configuration:c,secrets:s,key:"video/a b+中.mp4",date:date))
        XCTAssertThrowsError(try R2Signer.signedGET(configuration:c,secrets:s,key:"x",date:date,expires:0))
    }
    func testDeepSeekRequiresKeyWithoutNetworkAndPersonalEntitlement() async {
        do { _=try await DeepSeekConnection.test(apiKey:""); XCTFail("missing key must fail") } catch { XCTAssertTrue(error.localizedDescription.contains("Keychain")) }
        XCTAssertEqual(DeepSeekConnection.model,"deepseek-flash")
        XCTAssertTrue(PersonalEntitlement().isUnlocked)
    }
}
