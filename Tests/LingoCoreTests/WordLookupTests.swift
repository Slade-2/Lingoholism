import XCTest
@testable import LingoCore

final class WordLookupTests: XCTestCase {
    func testTokenizerPreservesContractionsHyphensAndUTF16Offsets() {
        let source="中文 🙂 It's chaotic—we’re gonna figure out a well-known phrase."
        let tokens=SubtitleTokenizer.tokens(source)
        XCTAssertEqual(tokens.map(\.text).joined(),source)
        XCTAssertEqual(tokens.filter(\.isWord).map(\.text),["It's","chaotic","we’re","gonna","figure","out","a","well-known","phrase"])
        for token in tokens { XCTAssertEqual((source as NSString).substring(with:NSRange(location:token.id,length:token.length)),token.text) }
    }
    func testRealDictionaryTargetsAndPhraseFromEitherWord() throws {
        let root=URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let dictionary=try DictionaryService(url:root.appendingPathComponent("DictionaryData/ecdict.sqlite"))
        let source="It's chaotic; we're gonna figure out why."
        for token in SubtitleTokenizer.tokens(source).filter(\.isWord) {
            let result=try dictionary.match(sentence:source,offset:token.id)
            if ["figure","out"].contains(token.text) {
                XCTAssertEqual(result.definition?.word,"figure out")
                XCTAssertEqual((source as NSString).substring(with:result.range),"figure out")
            }
            if token.text == "chaotic" { XCTAssertEqual(result.definition?.word,"chaotic") }
            if token.text == "It's" { XCTAssertEqual(result.definition?.word,"it's") }
        }
        let interrupted="figure, out"
        XCTAssertNotEqual(try dictionary.match(sentence:interrupted,offset:0).definition?.word,"figure out")
    }
    func testCacheSeparatesContextAndNormalizesLemma() throws {
        let path=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:path) }
        let store=try UserStore(url:path)
        try store.cacheExplanation("仅用于缓存测试的解释",lemma:"Chaotic",sentence:"It's chaotic.")
        XCTAssertEqual(try UserStore(url:path).cachedExplanation(lemma:"chaotic",sentence:"It's chaotic."),"仅用于缓存测试的解释")
        XCTAssertNil(try store.cachedExplanation(lemma:"chaotic",sentence:"Another chaotic day."))
        XCTAssertNotEqual(ContextCacheKey.make(lemma:"ab",sentence:"c"),ContextCacheKey.make(lemma:"a",sentence:"bc"))
    }
    func testVocabularyDeduplicatesAndPreservesAllSourceFields() throws {
        let path=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:path) }
        let store=try UserStore(url:path)
        let entry=VocabularyEntry(lemma:"CHAOTIC",displayForm:"chaotic",definition:WordDefinition(word:"chaotic",phonetic:"test phonetic",partOfSpeech:"a",chinese:"测试释义",english:"fixture definition",exchange:""),explanation:"fixture explanation",sentenceEN:"It's chaotic.",sentenceZH:"测试原句",mediaID:"fixture-media",cueID:"cue-4",startMs:1500,endMs:4200)
        try store.saveVocabulary(entry);try store.saveVocabulary(entry)
        XCTAssertEqual(try store.counts().words,1)
        let row=try XCTUnwrap(UserStore(url:path).vocabulary(lemma:"chaotic"))
        for (key,value) in ["display_form":"chaotic","phonetic":"test phonetic","part_of_speech":"a","meaning_zh":"测试释义","definition_en":"fixture definition","ai_explanation":"fixture explanation","source_media_id":"fixture-media","source_cue_id":"cue-4","sentence_start_ms":"1500","sentence_end_ms":"4200","sentence_en":"It's chaotic.","sentence_zh":"测试原句"] { XCTAssertEqual(row[key],value) }
        XCTAssertNotNil(UUID(uuidString:row["id"]!));XCTAssertNotNil(row["created_at"]);XCTAssertNotNil(row["updated_at"])
    }
    func testDeepSeekChatProtocolAndContextBinding() throws {
        let data=try DeepSeekExplainer.requestBody(lemma:"it's",sentence:"It's chaotic.")
        let json=try XCTUnwrap(JSONSerialization.jsonObject(with:data) as? [String:Any])
        XCTAssertEqual(json["model"] as? String,"deepseek-flash")
        XCTAssertEqual((json["thinking"] as? [String:String])?["type"],"disabled")
        let messages=try XCTUnwrap(json["messages"] as? [[String:String]])
        XCTAssertTrue(messages.last?["content"]?.contains("It's chaotic.") == true)
        XCTAssertTrue(messages.last?["content"]?.contains("it's") == true)
    }
}
