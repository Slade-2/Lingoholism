import XCTest
import LingoCore
@testable import LingoVisualQA

@MainActor final class LookupStateTests: XCTestCase {
    private func model(_ lookup: WordLookupModel) -> AppModel {
        let path=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at:path) }
        let root=URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return AppModel(dataDirectory:path,dictionaryURL:root.appendingPathComponent("DictionaryData/ecdict.sqlite"),lookup:lookup)
    }
    private func cue(_ sentence: String) -> BilingualCue {
        SubtitleTimeline.merge(english:SRTParser.parse("1\n00:00:01,000 --> 00:00:09,000\n"+sentence),chinese:[])[0]
    }
    private func finish(_ lookup: WordLookupModel) async throws {
        for _ in 0..<200 {
            if !lookup.loading,lookup.ai != .idle,lookup.ai != .loading { return }
            try await Task.sleep(for:.milliseconds(10))
        }
        XCTFail("lookup did not finish")
    }
    func testNoKeyDoesNotHideDictionaryOrRebuildPlayerAndSaveIsIdempotent() async throws {
        let lookup=WordLookupModel(loadSecrets:{ ServiceSecrets() })
        let model=model(lookup),player=model.playback.player
        model.playback.clock.position=12
        lookup.select(anchor:"test",cue:cue("It's chaotic."),offset:5,model:model)
        try await finish(lookup)
        XCTAssertEqual(lookup.definition?.word,"chaotic");XCTAssertEqual(lookup.ai,.noKey)
        XCTAssertTrue(model.playback.player === player);XCTAssertEqual(model.playback.clock.position,12)
        lookup.save(model:model);lookup.save(model:model)
        XCTAssertTrue(lookup.saved);XCTAssertEqual(try model.store?.counts().words,1)
    }
    func testOfflinePreservesDictionary() async throws {
        let lookup=WordLookupModel(loadSecrets:{ ServiceSecrets(deepSeekKey:"TESTONLY") },requestExplanation:{ _,_,_ in throw URLError(.notConnectedToInternet) })
        let model=model(lookup)
        lookup.select(anchor:"test",cue:cue("It's chaotic."),offset:0,model:model)
        try await finish(lookup)
        XCTAssertEqual(lookup.definition?.word,"it's");XCTAssertEqual(lookup.ai,.offline)
    }
    func testCompletedContextHitsCacheWithoutSecondNetworkRequest() async throws {
        var calls=0
        let lookup=WordLookupModel(loadSecrets:{ ServiceSecrets(deepSeekKey:"TESTONLY") },requestExplanation:{ _,word,sentence in calls+=1;XCTAssertEqual(word,"figure out");XCTAssertEqual(sentence,"We figure out why.");return "fixture context explanation" })
        let model=model(lookup),cue=cue("We figure out why.")
        lookup.select(anchor:"first",cue:cue,offset:3,model:model);try await finish(lookup)
        XCTAssertEqual(lookup.ai,.ready("fixture context explanation",cached:false))
        lookup.select(anchor:"second",cue:cue,offset:10,model:model);try await finish(lookup)
        XCTAssertEqual(lookup.ai,.ready("fixture context explanation",cached:true));XCTAssertEqual(calls,1)
    }
    func testStaleAIResultCannotReplaceLatestWord() async throws {
        let lookup=WordLookupModel(loadSecrets:{ ServiceSecrets(deepSeekKey:"TESTONLY") },requestExplanation:{ _,word,_ in try await Task.sleep(for:.milliseconds(50));return word })
        let model=model(lookup),cue=cue("It's chaotic.")
        lookup.select(anchor:"first",cue:cue,offset:0,model:model)
        lookup.select(anchor:"latest",cue:cue,offset:5,model:model);try await finish(lookup)
        XCTAssertEqual(lookup.lemma,"chaotic");XCTAssertEqual(lookup.ai,.ready("chaotic",cached:false))
    }
    func testPopoverClampsAtAllEdgesAndFlipsWithinWindow() {
        for size in [CGSize(width:888,height:636),CGSize(width:1148,height:776),CGSize(width:1512,height:918)] {
            let safe=CGRect(origin:.zero,size:size).insetBy(dx:16,dy:16)
            for point in [CGPoint(x:0,y:0),CGPoint(x:size.width,y:0),CGPoint(x:0,y:size.height-20),CGPoint(x:size.width,y:size.height-20)] {
                let result=WordPopoverLayer.placement(anchor:CGRect(origin:point,size:CGSize(width:20,height:20)),size:size)
                XCTAssertTrue(safe.contains(result.frame));XCTAssertEqual(result.frame.width,314)
                XCTAssertEqual(result.above,point.y>size.height/2)
            }
        }
    }

}
