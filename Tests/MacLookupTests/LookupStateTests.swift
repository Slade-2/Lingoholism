import XCTest
import SwiftUI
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

    func testHoverIsDelayedPureLocalAndUpgradeUsesFullLookup() async throws {
        var secretReads=0,networkCalls=0
        let lookup=WordLookupModel(loadSecrets:{ secretReads+=1;return ServiceSecrets() },requestExplanation:{ _,_,_ in networkCalls+=1;return "fixture" })
        let model=model(lookup),cue=cue("We figure out why.")
        model.playback.clock.playing=true
        lookup.hover(anchor:"hover",cue:cue,offset:3,model:model)
        try await Task.sleep(for:.milliseconds(100))
        XCTAssertNil(lookup.hoverPreview)
        lookup.leaveHoverWord("hover")
        try await Task.sleep(for:.milliseconds(450))
        XCTAssertNil(lookup.hoverPreview)
        lookup.hover(anchor:"hover",cue:cue,offset:10,model:model)
        for _ in 0..<200 {
            if lookup.hoverPreview != nil { break }
            try await Task.sleep(for:.milliseconds(10))
        }
        XCTAssertEqual(lookup.hoverPreview?.word,"figure out")
        XCTAssertEqual(secretReads,0);XCTAssertEqual(networkCalls,0)
        XCTAssertFalse(model.playback.clock.playing);XCTAssertNil(lookup.anchor)
        lookup.select(anchor:"click",cue:cue,offset:10,model:model)
        XCTAssertNil(lookup.hoverPreview);XCTAssertFalse(model.playback.clock.playing)
        try await finish(lookup)
        XCTAssertEqual(secretReads,1);XCTAssertEqual(networkCalls,0)
    }
    func testCacheHitDoesNotReadKeychainAndNewSentenceMisses() async throws {
        var reads=0,calls=0
        let lookup=WordLookupModel(loadSecrets:{ reads+=1;return ServiceSecrets(deepSeekKey:"TESTONLY") },requestExplanation:{ _,_,_ in calls+=1;return "fixture explanation" })
        let model=model(lookup)
        lookup.select(anchor:"a",cue:cue("It's chaotic."),offset:5,model:model);try await finish(lookup)
        lookup.close()
        lookup.select(anchor:"b",cue:cue("It's chaotic."),offset:5,model:model);try await finish(lookup)
        XCTAssertEqual(reads,1);XCTAssertEqual(calls,1);XCTAssertEqual(lookup.ai,.ready("fixture explanation",cached:true))
        lookup.select(anchor:"c",cue:cue("A chaotic day."),offset:2,model:model);try await finish(lookup)
        XCTAssertEqual(reads,2);XCTAssertEqual(calls,2)
    }

    func testMediaCardsHaveEqualHeightForEverySourceAndState() {
        let model=model(WordLookupModel(loadSecrets:{ ServiceSecrets() }))
        for width: CGFloat in [220,260,404] {
            var heights: [CGFloat]=[]
            for source in [ContentItem.Source.local,.r2] {
                for kind in [LibraryItem.Kind.video,.audio] {
                    var item=ContentItem(id:UUID().uuidString,title:kind == .video ? "Short" : String(repeating:"Long title ",count:12),kind:kind,source:source,addedAt:"",mediaKey:"",englishKey:source == .r2 ? "en" : nil,chineseKey:source == .r2 ? "zh" : nil,durationMs:source == .r2 ? nil : 120000)
                    item.missing=source == .local;item.difficulty=source == .local ? "中级" : nil
                    let view=NSHostingView(rootView:ContentTile(item:item).environmentObject(model).frame(width:width))
                    heights.append(view.fittingSize.height)
                }
            }
            XCTAssertGreaterThan(heights[0],200)
            for height in heights { XCTAssertEqual(height,heights[0],accuracy:0.5) }
        }
    }

    func testHoverDelayContinuityUpgradeAndDisabledPreference() async throws {
        let lookup=WordLookupModel(loadSecrets:{ ServiceSecrets() })
        let model=model(lookup),cue=cue("It's chaotic.")
        model.playback.clock.playing=true
        lookup.hover(anchor:"region:0",cue:cue,offset:0,model:model)
        try await Task.sleep(for:.milliseconds(100))
        XCTAssertTrue(model.playback.clock.playing)
        for _ in 0..<200 { if lookup.hoverPreview != nil { break };try await Task.sleep(for:.milliseconds(10)) }
        XCTAssertFalse(model.playback.clock.playing)
        lookup.hideHover(endSession:false)
        lookup.hover(anchor:"region:5",cue:cue,offset:5,model:model)
        try await Task.sleep(for:.milliseconds(100))
        XCTAssertFalse(model.playback.clock.playing)
        for _ in 0..<200 { if lookup.hoverPreview != nil { break };try await Task.sleep(for:.milliseconds(10)) }
        XCTAssertEqual(lookup.hoverPreview?.word,"chaotic")
        lookup.select(anchor:"click",cue:cue,offset:5,model:model)
        XCTAssertNil(lookup.hoverPreview);XCTAssertFalse(model.playback.clock.playing)
        lookup.close(allowResume:false)
        model.pauseLookup=false;model.playback.clock.playing=true
        lookup.hover(anchor:"region:0",cue:cue,offset:0,model:model)
        for _ in 0..<200 { if lookup.hoverPreview != nil { break };try await Task.sleep(for:.milliseconds(10)) }
        XCTAssertTrue(model.playback.clock.playing)
        lookup.hideHover();XCTAssertTrue(model.playback.clock.playing)
    }

}
