import XCTest
import SwiftUI
import AVFoundation
import LingoCore
@testable import LingoholismiOS

@MainActor final class AppPreferenceTests: XCTestCase {
    func testClearRealModelMediaCacheKeepsEveryPreferenceAndReload() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        let model=IOSAppModel(dataDirectory:root.appendingPathComponent("User"),cacheDirectory:root.appendingPathComponent("Cache"))
        let store=try XCTUnwrap(model.repository?.store),cache=try XCTUnwrap(model.mediaCache)
        model.english=false;model.chinese=false;model.autoFollow=false;model.pauseLookup=false
        model.english=true;model.chinese=true;model.autoFollow=true;model.pauseLookup=true;model.speed=1.25
        let preferences=["subtitle.en":"true","subtitle.zh":"true","transcript.follow":"true","lookup.pause":"true","playback.speed":"1.25"]
        for (key,value) in preferences { XCTAssertEqual(try store.setting(key),value,key) }
        let handle=try cache.open(mediaID:"test",version:"1",fileExtension:"mp3")
        try cache.accept(handle,status:200,start:0,total:20,etag:nil,contentType:nil);try cache.write(Data(count:20),at:0,to:handle)
        XCTAssertEqual(cache.usage,20)
        model.leavePlayer();model.clearMediaCache();model.snapshot();model.leavePlayer()
        XCTAssertEqual(cache.usage,0);XCTAssertEqual(model.cacheBytes,0)
        XCTAssertTrue(model.english);XCTAssertTrue(model.chinese);XCTAssertTrue(model.autoFollow);XCTAssertTrue(model.pauseLookup);XCTAssertEqual(model.speed,1.25)
        for (key,value) in preferences { XCTAssertEqual(try store.setting(key),value,key) }
        let reopened=IOSAppModel(dataDirectory:root.appendingPathComponent("User"),cacheDirectory:root.appendingPathComponent("Cache"))
        XCTAssertTrue(reopened.english);XCTAssertTrue(reopened.chinese);XCTAssertTrue(reopened.autoFollow);XCTAssertTrue(reopened.pauseLookup);XCTAssertEqual(reopened.speed,1.25)
    }
    func testEnglishSelectionPersistsBeforeClearWithoutDependingOnSettingsViewLifetime() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString),user=root.appendingPathComponent("User")
        try FileManager.default.createDirectory(at:user,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:root) }
        let seed=try UserStore(url:user.appendingPathComponent("user.sqlite"))
        let values=["subtitle.en":"false","subtitle.zh":"true","transcript.follow":"true","lookup.pause":"true","playback.speed":"1.25"]
        for (key,value) in values { try seed.setSetting(key,value:value) }
        let model=IOSAppModel(dataDirectory:user,cacheDirectory:root.appendingPathComponent("Cache"))
        XCTAssertFalse(model.english)
        // This is the Settings Toggle binding setter. It must not rely on a later
        // view onChange callback which may disappear with the settings/control view.
        model.english=true
        XCTAssertEqual(try seed.setting("subtitle.en"),"true")
        model.clearMediaCache()
        XCTAssertTrue(model.english)
        for (key,value) in values { XCTAssertEqual(try seed.setting(key),key == "subtitle.en" ? "true" : value,key) }
        let reopened=IOSAppModel(dataDirectory:user,cacheDirectory:root.appendingPathComponent("Cache"))
        XCTAssertTrue(reopened.english);XCTAssertTrue(reopened.chinese);XCTAssertTrue(reopened.autoFollow);XCTAssertTrue(reopened.pauseLookup)
        XCTAssertEqual(reopened.speed,1.25)
    }

    func testClearKeepsMixedOffPreferencesAndConfiguredCapacity() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        let model=IOSAppModel(dataDirectory:root.appendingPathComponent("User"),cacheDirectory:root.appendingPathComponent("Cache"))
        let store=try XCTUnwrap(model.repository?.store)
        model.english=false;model.english=true;model.chinese=false;model.autoFollow=false;model.pauseLookup=false;model.speed=0.75
        model.setCacheLimit(512*1024*1024)
        let values=["subtitle.en":"true","subtitle.zh":"false","transcript.follow":"false","lookup.pause":"false","playback.speed":"0.75","cache.media.limit":String(512*1024*1024)]
        model.clearMediaCache();model.snapshot()
        XCTAssertTrue(model.english);XCTAssertFalse(model.chinese);XCTAssertFalse(model.autoFollow);XCTAssertFalse(model.pauseLookup);XCTAssertEqual(model.speed,0.75)
        for (key,value) in values { XCTAssertEqual(try store.setting(key),value,key) }
        XCTAssertEqual(model.cacheLimit,512*1024*1024)
        XCTAssertEqual(model.mediaCache?.capacity,512*1024*1024)
    }

    func testPlayerSubtitleMigrationAndIndependentImmediatePersistence() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        let user=root.appendingPathComponent("User"),cache=root.appendingPathComponent("Cache")
        try FileManager.default.createDirectory(at:user,withIntermediateDirectories:true)
        let store=try UserStore(url:user.appendingPathComponent("user.sqlite"))
        try store.setSetting("subtitle.en",value:"false");try store.setSetting("subtitle.zh",value:"true")
        let model=IOSAppModel(dataDirectory:user,cacheDirectory:cache)
        XCTAssertFalse(model.playerEnglish);XCTAssertTrue(model.playerChinese)
        model.cyclePlayerSubtitles();model.cyclePlayerSubtitles();model.cyclePlayerSubtitles()
        XCTAssertFalse(model.english);XCTAssertTrue(model.chinese)
        XCTAssertEqual(try store.setting("player.subtitle.mode"),"english")
        XCTAssertNil(try store.setting("player.subtitle.en"));XCTAssertNil(try store.setting("player.subtitle.zh"))
        model.english=true;model.chinese=false;model.clearMediaCache()
        let reopened=IOSAppModel(dataDirectory:user,cacheDirectory:cache)
        XCTAssertTrue(reopened.playerEnglish);XCTAssertFalse(reopened.playerChinese)
        XCTAssertTrue(reopened.english);XCTAssertFalse(reopened.chinese)
        reopened.english=false;reopened.chinese=true
        XCTAssertTrue(reopened.playerEnglish);XCTAssertFalse(reopened.playerChinese)
    }

    func testWordHitTargetUsesVisualShortWordBoundsAndWrappedLines() {
        let frames=[0:CGRect(x:0,y:0,width:31,height:44),5:CGRect(x:35,y:0,width:45,height:44),12:CGRect(x:84,y:0,width:8,height:44),14:CGRect(x:96,y:0,width:25,height:44),19:CGRect(x:125,y:0,width:31,height:44),24:CGRect(x:0,y:44,width:80,height:44)]
        for (id,frame) in frames { XCTAssertEqual(IOSWordHitTarget.closest(to:CGPoint(x:frame.midX,y:frame.midY),frames:frames),id) }
        XCTAssertEqual(IOSWordHitTarget.closest(to:CGPoint(x:94,y:22),frames:frames),12)
        XCTAssertNil(IOSWordHitTarget.closest(to:.zero,frames:[:]))
    }

    func testVideoChromeDeadlineAndInteractionReset() {
        var time=0.0;let state=IOSVideoControlsState(now:{time})
        state.playing(true);XCTAssertEqual(state.deadline,3)
        state.expire(at:2.99);XCTAssertTrue(state.visible)
        time=2;state.interact();XCTAssertEqual(state.deadline,5)
        state.expire(at:3);XCTAssertTrue(state.visible)
        state.expire(at:5);XCTAssertFalse(state.visible)
        state.toggle();XCTAssertTrue(state.visible)
    }
    func testVideoChromePausedLookupAndScrubHoldNeverExpire() {
        let state=IOSVideoControlsState(now:{0})
        state.expire(at:100);XCTAssertTrue(state.visible)
        state.playing(true);state.holding(true);state.expire(at:100);XCTAssertTrue(state.visible)
        state.holding(true,reason:"transcript");state.holding(false);state.expire(at:100);XCTAssertTrue(state.visible)
        state.holding(false,reason:"transcript");XCTAssertEqual(state.deadline,3)
        state.lookup(true);state.expire(at:100);XCTAssertTrue(state.visible)
        state.lookup(false);XCTAssertEqual(state.deadline,3)
        state.playing(false);state.expire(at:100);state.toggle();XCTAssertTrue(state.visible);XCTAssertNil(state.deadline)
    }

    func testVideoChromeRealTimerExpiresWithoutManualAdvance() async throws {
        let state=IOSVideoControlsState()
        state.playing(true)
        try await Task.sleep(for:.seconds(3.3))
        XCTAssertFalse(state.visible)
        state.playing(false);XCTAssertTrue(state.visible)
    }

    func testFourLegacyPlayerCombinationsMigrateWithoutChangingOtherKeys() throws {
        for (en,zh,mode) in [(true,true,IOSSubtitleMode.bilingual),(true,false,.english),(false,true,.chinese),(false,false,.off)] {
            let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at:root) }
            try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
            let store=try UserStore(url:root.appendingPathComponent("user.sqlite"))
            let old=["player.subtitle.en":String(en),"player.subtitle.zh":String(zh),"subtitle.en":String(!en),"subtitle.zh":String(!zh),"lookup.pause":"false","transcript.follow":"false","playback.speed":"1.25"]
            for (key,value) in old { try store.setSetting(key,value:value) }
            let model=IOSAppModel(dataDirectory:root,cacheDirectory:root.appendingPathComponent("Cache"))
            XCTAssertEqual(model.playerSubtitleMode,mode);XCTAssertEqual(model.playerEnglish,en);XCTAssertEqual(model.playerChinese,zh)
            XCTAssertEqual(try store.setting("player.subtitle.mode"),mode.rawValue)
            for (key,value) in old { XCTAssertEqual(try store.setting(key),value,key) }
            model.cyclePlayerSubtitles()
            XCTAssertEqual(IOSAppModel(dataDirectory:root,cacheDirectory:root.appendingPathComponent("Cache")).playerSubtitleMode,mode.next)
            for (key,value) in old { XCTAssertEqual(try store.setting(key),value,key) }
        }
    }
    func testSubtitleCycleDefaultsAndSavedModeTakesPrecedence() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        let model=IOSAppModel(dataDirectory:root,cacheDirectory:root.appendingPathComponent("Cache"))
        XCTAssertEqual(model.playerSubtitleMode,.bilingual)
        for (mode,en,zh) in [(IOSSubtitleMode.english,true,false),(.chinese,false,true),(.off,false,false),(.bilingual,true,true)] {
            model.cyclePlayerSubtitles();XCTAssertEqual(model.playerSubtitleMode,mode);XCTAssertEqual(model.playerEnglish,en);XCTAssertEqual(model.playerChinese,zh)
            XCTAssertEqual(IOSAppModel(dataDirectory:root,cacheDirectory:root.appendingPathComponent("Cache")).playerSubtitleMode,mode)
        }
        try model.repository?.store.setSetting("player.subtitle.en",value:"false")
        try model.repository?.store.setSetting("player.subtitle.zh",value:"false")
        XCTAssertEqual(IOSAppModel(dataDirectory:root,cacheDirectory:root.appendingPathComponent("Cache")).playerSubtitleMode,.bilingual)
    }
    private func layoutCues() -> [BilingualCue] {
        SubtitleTimeline.merge(english:SRTParser.parse("1\n00:00:01,000 --> 00:00:02,000\nOne sentence\n\n2\n00:00:03,000 --> 00:00:04,000\nNext sentence"),chinese:SRTParser.parse("1\n00:00:01,000 --> 00:00:02,000\n第一句\n\n2\n00:00:03,000 --> 00:00:04,000\n第二句"))
    }
    func testTranscriptRetainsCompletedRowUntilNextCueStarts() {
        let cues=layoutCues()
        for (time,index,fraction) in [(0.999,nil,0.0),(1,0,0),(1.5,0,0.5),(2,0,1),(2.999,0,1),(3,1,0),(3.5,1,0.5),(4,nil,0),(1.25,0,0.25)] as [(Double,Int?,Double)] {
            let current=IOSTranscriptFrame(position:time,cues:cues).index
            XCTAssertEqual(current,index)
            if let current { XCTAssertEqual(IOSTranscriptFrame.progress(position:time,cue:cues[current]),fraction,accuracy:0.000001) }
        }
        XCTAssertNil(IOSTranscriptFrame(position:.nan,cues:cues).index)
        XCTAssertNil(SubtitleTimeline.activeIndex(at:2500,in:cues),"Captions must still disappear in a gap")
    }
    func testProgressLayerInterpolatesAndFreezesInGapAndPause() throws {
        let view=IOSProgressFillView(frame:CGRect(x:0,y:0,width:200,height:80))
        view.configure(fraction:0.25,remaining:1.5,playing:true,base:.white,color:.blue)
        let animation=try XCTUnwrap(view.fill.animation(forKey:"cue-progress") as? CABasicAnimation)
        XCTAssertEqual(animation.fromValue as? Double,50);XCTAssertEqual(animation.toValue as? Double,200);XCTAssertEqual(animation.duration,1.5)
        view.configure(fraction:1,remaining:0,playing:true,base:.white,color:.blue)
        XCTAssertNil(view.fill.animation(forKey:"cue-progress"));XCTAssertEqual(view.fill.bounds.width,200)
        view.configure(fraction:0.3,remaining:1,playing:false,base:.white,color:.blue,resetRevision:1)
        XCTAssertNil(view.fill.animation(forKey:"cue-progress"));XCTAssertEqual(view.fill.bounds.width,60)
    }
    func testTranscriptFillDenseSamplesAcrossVariableCueDurationsAndGaps() throws {
        let intervals=[(1_000,1_600),(2_100,4_100),(7_100,8_300)]
        func timestamp(_ ms:Int)->String { String(format:"00:00:%02d,%03d",ms/1000,ms%1000) }
        let english=intervals.enumerated().map { index,pair in "\(index+1)\n\(timestamp(pair.0)) --> \(timestamp(pair.1))\nEN-\(index+1)" }.joined(separator:"\n\n")
        let chinese=intervals.enumerated().map { index,pair in "\(index+1)\n\(timestamp(pair.0)) --> \(timestamp(pair.1))\n中-\(index+1)" }.joined(separator:"\n\n")
        let cues=SubtitleTimeline.merge(english:SRTParser.parse(english),chinese:SRTParser.parse(chinese))
        XCTAssertEqual(cues.map { $0.endMs-$0.startMs },[600,2_000,1_200])
        XCTAssertEqual(cues[1].startMs-cues[0].endMs,500)
        XCTAssertEqual(cues[2].startMs-cues[1].endMs,3_000)
        var samples=0
        for ms in stride(from:990,through:8_310,by:10) {
            let position=Double(ms)/1000
            let frame=IOSTranscriptFrame(position:position,cues:cues)
            let active=intervals.firstIndex { ms >= $0.0 && ms < $0.1 }
            let expected=active ?? intervals.indices.last(where:{ intervals[$0].1 <= ms && $0+1<intervals.count && ms<intervals[$0+1].0 })
            XCTAssertEqual(frame.index,expected,"position=\(ms)ms")
            if let expected {
                let cue=cues[expected]
                let expectedFraction=min(1,max(0,Double(ms-cue.startMs)/Double(cue.endMs-cue.startMs)))
                XCTAssertEqual(IOSTranscriptFrame.progress(position:position,cue:cue),expectedFraction,accuracy:0.000001,"position=\(ms)ms")
            }
            samples+=1
        }
        XCTAssertGreaterThan(samples,700)
        let paused=IOSProgressFillView(frame:CGRect(x:0,y:0,width:200,height:48))
        paused.configure(fraction:0.75,remaining:0,playing:false,base:.white,color:.blue)
        XCTAssertNil(paused.fill.animation(forKey:"cue-progress"));XCTAssertEqual(paused.fill.bounds.width,150)
        paused.configure(fraction:0.25,remaining:0,playing:false,base:.white,color:.blue,resetRevision:1) // seek recomputes from the new media position
        XCTAssertNil(paused.fill.animation(forKey:"cue-progress"));XCTAssertEqual(paused.fill.bounds.width,50)
        print("iOS transcript fill: \(samples) samples at 10ms across 0.6/2.0/1.2s cues and 0.5/3.0s gaps; pause and seek widths verified")
    }
    func testIOSSubtitleAndTranscriptPairingAt669DenseBoundaries() {
        func stamp(_ ms:Int)->String { String(format:"%02d:%02d:%02d,%03d",ms/3_600_000,ms/60_000%60,ms/1_000%60,ms%1_000) }
        let english=(0..<669).map { index in
            let start=806_040+index*640
            return "\(index+1)\n\(stamp(start)) --> \(stamp(start+600))\nEN-\(index+1)"
        }.joined(separator:"\n\n")
        let chinese=(0..<669).map { index in
            let start=806_039+index*640 // 1ms earlier than English, a synthetic boundary skew
            return "\(index+1)\n\(stamp(start)) --> \(stamp(start+599))\n中-\(index+1)"
        }.joined(separator:"\n\n")
        let en=SRTParser.parse(english),zh=SRTParser.parse(chinese)
        let cues=SubtitleTimeline.merge(english:en,chinese:zh),chineseCues=SubtitleTimeline.merge(english:[],chinese:zh)
        XCTAssertEqual(cues.count,669);XCTAssertEqual(chineseCues.count,669)
        XCTAssertNil(IOSPlayerSubtitleFrame(position:806.679,cues:cues).cue)
        let second=IOSPlayerSubtitleFrame(position:806.680,cues:cues)
        XCTAssertEqual(second.index,1);XCTAssertEqual(second.cue?.english,"EN-2");XCTAssertEqual(second.cue?.chinese,"中-2")
        var mismatches:[String]=[],mismatchCount=0,samples=0
        func sample(_ ms:Int) {
            let position=Double(ms)/1000
            let frame=IOSPlayerSubtitleFrame(position:position,cues:cues)
            let overlayEnglish=frame.cue?.english.isEmpty == false ? frame.index : nil
            let overlayChinese=frame.cue?.chinese.isEmpty == false ? frame.index : nil
            XCTAssertEqual(frame.index,SubtitleTimeline.activeIndex(at:ms,in:cues))
            let list=IOSTranscriptFrame.index(position:position,cues:cues)
            if (overlayEnglish == nil) != (overlayChinese == nil) || (overlayEnglish != nil && overlayEnglish != overlayChinese) || (overlayEnglish != nil && list != overlayEnglish) {
                mismatchCount+=1
                if mismatches.count<5 { mismatches.append("\(ms)ms: overlay EN=\(String(describing:overlayEnglish)) ZH=\(String(describing:overlayChinese)); list=\(String(describing:list))") }
            }
            samples+=1
        }
        let first=cues[0].startMs,last=cues[cues.count-1].endMs
        for cue in cues { for ms in [cue.startMs-1,cue.startMs,cue.startMs+1,cue.endMs-1,cue.endMs,cue.endMs+1] { sample(ms) } }
        for ms in stride(from:first-1,through:last+40,by:10) { sample(ms) }
        XCTAssertGreaterThan(samples,46_000)
        print("iOS paired-caption boundary sweep: \(samples) samples, \(mismatchCount) mismatches; first: \(mismatches.joined(separator:"; "))")
        XCTAssertTrue(mismatches.isEmpty,"iOS overlay/list pairing mismatch in synthetic 1ms-skew timeline: \(mismatches.joined(separator:"; "))")
    }
    func testFollowScrollAnimatesBackwardForwardPausedAndResume() async throws { try await checkFollowScroll(width:340,height:400) }
    func testFullscreenPanelFollowScrollAnimatesInBothDirections() async throws { try await checkFollowScroll(width:420,height:280) }
    private func checkFollowScroll(width:CGFloat,height:CGFloat) async throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent("I5-Fix4-Follow-"+UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        let model=IOSAppModel(dataDirectory:root,cacheDirectory:root.appendingPathComponent("Cache")),coordinator=model.playback,follow=IOSTranscriptFollowState()
        coordinator.freezeClockForPreview()
        func stamp(_ second:Int)->String { String(format:"00:%02d:%02d,000",second/60,second%60) }
        let english=(0..<60).map { "\($0+1)\n\(stamp($0)) --> \(stamp($0+1))\nSentence \($0+1)" }.joined(separator:"\n\n")
        coordinator.cues=SubtitleTimeline.merge(english:SRTParser.parse(english),chinese:[])
        coordinator.clock.position=30;coordinator.clock.cueIndex=30;coordinator.clock.playing=true
        let host=UIHostingController(rootView:IOSTranscript(coordinator:coordinator,followState:follow).environmentObject(model).frame(width:width,height:height))
        let window=UIWindow(windowScene:try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene))
        window.rootViewController=host;window.makeKeyAndVisible();host.view.frame=window.bounds;host.view.layoutIfNeeded()
        defer { window.isHidden=true;window.rootViewController=nil }
        try await Task.sleep(for:.milliseconds(400))
        func descendants(_ v:UIView)->[UIView] { [v]+v.subviews.flatMap { descendants($0) } }
        let scroll=try XCTUnwrap(descendants(host.view).first { $0 is UIScrollView } as? UIScrollView)
        func offset()->Double { Double(scroll.layer.presentation()?.bounds.origin.y ?? scroll.contentOffset.y) }
        var records=["scenario,sample,offset"]
        func transition(_ name:String,_ action:()->Void) async throws {
            let start=offset();action();var samples=[Double]()
            for sample in 0..<24 { try await Task.sleep(for:.milliseconds(16));let value=offset();samples.append(value);records.append("\(name),\(sample),\(value)") }
            let end=offset(),low=min(start,end),high=max(start,end)
            XCTAssertGreaterThan(abs(end-start),5,"\(name) must reach a different row")
            XCTAssertGreaterThanOrEqual(samples.filter { $0>low+2 && $0<high-2 }.count,3,"\(name) needs intermediate displayed offsets, start=\(start), end=\(end), samples=\(samples)")
            print("Fix4 follow \(name): \(start) → \(end), intermediate=\(samples.filter { $0>low+2 && $0<high-2 }.count)")
        }
        try await transition("playing-backward") { coordinator.clock.position=29;coordinator.clock.cueIndex=29 }
        try await transition("playing-next") { coordinator.clock.position=30;coordinator.clock.cueIndex=30 }
        coordinator.clock.playing=false
        try await transition("paused-previous") { coordinator.clock.position=28;coordinator.clock.cueIndex=28 }
        try await transition("paused-far-forward") { coordinator.clock.position=44;coordinator.clock.cueIndex=44 }
        follow.setEnabled(false);let stopped=offset();coordinator.clock.position=20;coordinator.clock.cueIndex=20
        try await Task.sleep(for:.milliseconds(350));XCTAssertEqual(offset(),stopped,accuracy:1,"Follow off must not reposition")
        try await transition("enable-follow") { follow.setEnabled(true) }
        follow.following=false;let manual=offset();coordinator.clock.position=24;coordinator.clock.cueIndex=24
        try await Task.sleep(for:.milliseconds(350));XCTAssertEqual(offset(),manual,accuracy:1,"Manual-scroll suspension must remain")
        try await transition("return-current") { follow.following=true }
        let attachment=XCTAttachment(string:records.joined(separator:"\n"));attachment.name="Fix4-follow-offsets.csv";attachment.lifetime = .keepAlways;add(attachment)
    }
    func testTranscriptRowRendersBothLanguagesInEveryPlayerModeAndLegacyListState() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        let model=IOSAppModel(dataDirectory:root,cacheDirectory:root.appendingPathComponent("Cache")),cues=layoutCues()
        model.playback.freezeClockForPreview();model.playback.cues=cues
        model.english=false;model.chinese=false
        func render(_ cue: BilingualCue) throws -> Data {
            let renderer=ImageRenderer(content:IOSTranscriptRow(cue:cue,index:0,coordinator:model.playback).environmentObject(model).frame(width:340))
            return try XCTUnwrap(renderer.uiImage?.pngData())
        }
        let bilingual=try render(cues[0])
        let englishOnly=SubtitleTimeline.merge(english:SRTParser.parse("1\n00:00:01,000 --> 00:00:02,000\nOne sentence"),chinese:[])[0]
        let chineseOnly=SubtitleTimeline.merge(english:[],chinese:SRTParser.parse("1\n00:00:01,000 --> 00:00:02,000\n第一句"))[0]
        XCTAssertNotEqual(bilingual,try render(englishOnly));XCTAssertNotEqual(bilingual,try render(chineseOnly))
        for _ in IOSSubtitleMode.allCases { model.cyclePlayerSubtitles();XCTAssertEqual(try render(cues[0]),bilingual) }
    }

    func testPlayerSubtitleCycleChangesRenderedVisibilityOnly() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        let model=IOSAppModel(dataDirectory:root,cacheDirectory:root.appendingPathComponent("Cache")),cues=layoutCues()
        model.playback.freezeClockForPreview();model.playback.cues=cues;model.playback.chineseCues=cues
        model.playback.clock.position=1.5
        func render() throws -> Data {
            let renderer=ImageRenderer(content:IOSCurrentSubtitle(coordinator:model.playback).environmentObject(model).frame(width:320,height:160,alignment:.bottom))
            return try XCTUnwrap(renderer.uiImage?.pngData())
        }
        var rendered:[IOSSubtitleMode:Data]=[.bilingual:try render()]
        for expected in [IOSSubtitleMode.english,.chinese,.off,.bilingual] {
            model.cyclePlayerSubtitles();XCTAssertEqual(model.playerSubtitleMode,expected)
            rendered[expected]=try render()
        }
        XCTAssertNotEqual(rendered[.bilingual],rendered[.english])
        XCTAssertNotEqual(rendered[.english],rendered[.chinese])
        XCTAssertNotEqual(rendered[.off],rendered[.bilingual])
        XCTAssertEqual(try model.repository?.store.setting("player.subtitle.mode"),"bilingual")
    }

    func testLongSubtitleWrappingAtAccessibilityDynamicType() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        let model=IOSAppModel(dataDirectory:root,cacheDirectory:root.appendingPathComponent("Cache"))
        let long=String(repeating:"A deliberately long English sentence with searchable words ",count:18)
        let chinese=String(repeating:"这是用于大字体冒烟测试的中文翻译。",count:12)
        let enCue=try XCTUnwrap(SRTParser.parse("1\n00:00:01,000 --> 00:00:04,000\n"+long).first)
        let zhCue=try XCTUnwrap(SRTParser.parse("1\n00:00:01,000 --> 00:00:04,000\n"+chinese).first)
        let cue=try XCTUnwrap(SubtitleTimeline.merge(english:[enCue],chinese:[zhCue]).first)
        model.playback.freezeClockForPreview();model.playback.cues=[cue];model.playback.chineseCues=SubtitleTimeline.merge(english:[],chinese:[zhCue])
        let row=ImageRenderer(content:IOSTranscriptRow(cue:cue,index:0,coordinator:model.playback).environmentObject(model).environment(\.dynamicTypeSize,.accessibility5).frame(width:320,alignment:.leading))
        row.scale=1;row.proposedSize=ProposedViewSize(width:320,height:nil)
        let rowImage=try XCTUnwrap(row.uiImage)
        XCTAssertLessThanOrEqual(rowImage.size.width,320)
        XCTAssertGreaterThan(rowImage.size.height,300,"Long transcript row should wrap instead of clipping to one line")
        model.playback.clock.position=2
        let overlay=ImageRenderer(content:IOSCurrentSubtitle(coordinator:model.playback).environmentObject(model).environment(\.dynamicTypeSize,.accessibility5).frame(width:320,height:480,alignment:.bottom))
        overlay.scale=1
        let overlayImage=try XCTUnwrap(overlay.uiImage)
        XCTAssertLessThanOrEqual(overlayImage.size.width,320)
        XCTAssertEqual(overlayImage.size.height,480)
        print("iOS accessibility5 render bounds: transcript row \(rowImage.size), video caption container \(overlayImage.size)")
    }

    func testPlaybackSubtitleWordLookupPausesResumesAndSavesToVocabulary() async throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        let media=root.appendingPathComponent("lookup.wav")
        var wave=Data()
        func text(_ value:String) { wave.append(contentsOf:value.utf8) }
        func number<T:FixedWidthInteger>(_ value:T) { var little=value.littleEndian;withUnsafeBytes(of:&little) { wave.append(contentsOf:$0) } }
        let sampleCount=8_000,byteCount=sampleCount*2
        text("RIFF");number(UInt32(36+byteCount));text("WAVEfmt ");number(UInt32(16));number(UInt16(1));number(UInt16(1));number(UInt32(8_000));number(UInt32(16_000));number(UInt16(2));number(UInt16(16));text("data");number(UInt32(byteCount));wave.append(Data(count:byteCount))
        try wave.write(to:media)
        let model=IOSAppModel(dataDirectory:root.appendingPathComponent("User"),cacheDirectory:root.appendingPathComponent("Cache"))
        defer { model.playback.unload() }
        let store=try XCTUnwrap(model.repository?.store)
        let item=ContentItem(id:"lookup-fixture",title:"Lookup fixture",kind:.audio,source:.local,addedAt:"",mediaKey:media.path,durationMs:1_000)
        await model.playback.load(item,store:store,rate:1,onSave:{},resolve:{ PlaybackMedia(url:media) })
        let cue=try XCTUnwrap(SubtitleTimeline.merge(english:SRTParser.parse("1\n00:00:00,000 --> 00:00:01,000\nWe figure out why."),chinese:SRTParser.parse("1\n00:00:00,000 --> 00:00:01,000\n我们想明白。" )).first)
        model.playback.play();XCTAssertTrue(model.playback.clock.playing)
        let lookup=try XCTUnwrap(model.lookup)
        await lookup.select(cue:cue,offset:3,pause:model.pauseLookup)
        XCTAssertTrue(lookup.presented);XCTAssertEqual(lookup.lemma,"figure out");XCTAssertFalse(model.playback.clock.playing)
        lookup.close();XCTAssertFalse(lookup.presented);XCTAssertTrue(model.playback.clock.playing)
        await lookup.select(cue:cue,offset:3,pause:model.pauseLookup);lookup.save()
        XCTAssertTrue(lookup.saved)
        let saved=try XCTUnwrap(store.vocabulary(lemma:"figure out"))
        XCTAssertEqual(saved["source_media_id"],item.id);XCTAssertEqual(saved["source_cue_id"],cue.id)
        XCTAssertEqual(saved["sentence_en"],cue.english);XCTAssertEqual(saved["sentence_zh"],cue.chinese)
    }

    private func rgba(_ image: UIImage) throws -> (bytes:[UInt8],width:Int,height:Int) {
        let cg=try XCTUnwrap(image.cgImage),width=cg.width,height=cg.height
        var bytes=[UInt8](repeating:0,count:width*height*4)
        let colorSpace=try XCTUnwrap(CGColorSpace(name:CGColorSpace.sRGB))
        let context=try XCTUnwrap(CGContext(data:&bytes,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,space:colorSpace,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(cg,in:CGRect(x:0,y:0,width:width,height:height))
        return (bytes,width,height)
    }
    func testMediaHeaderAndFullscreenButtonHaveTransparentBackgrounds() throws {
        let header=ImageRenderer(content:IOSPlayerHeader(title:"A title",back:{},settings:{}).frame(width:320,height:44))
        let button=ImageRenderer(content:IOSMediaIconButton(symbol:"arrow.up.left.and.arrow.down.right",label:"全屏",action:{}))
        for image in [try XCTUnwrap(header.uiImage),try XCTUnwrap(button.uiImage)] {
            let pixels=try rgba(image)
            let painted=stride(from:3,to:pixels.bytes.count,by:4).filter { pixels.bytes[$0]>10 }.count
            XCTAssertGreaterThan(painted,0)
            XCTAssertLessThan(Double(painted)/Double(pixels.width*pixels.height),0.4,"Media chrome must not paint a background block")
        }
    }
    func testSessionFollowSwitchDefaultsOnOverridesManualPauseWithoutWritingPreferences() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        let model=IOSAppModel(dataDirectory:root,cacheDirectory:root.appendingPathComponent("Cache"))
        let store=try XCTUnwrap(model.repository?.store)
        let before=try UserStore.allowedSettings.sorted().map { try store.setting($0) }
        let follow=IOSTranscriptFollowState()
        XCTAssertTrue(follow.enabled);XCTAssertTrue(follow.shouldFollow)
        follow.following=false;XCTAssertFalse(follow.shouldFollow)
        follow.toggleEnabled();XCTAssertFalse(follow.enabled)
        follow.following=true;XCTAssertFalse(follow.shouldFollow,"Switch off has priority over resume")
        let cues=layoutCues()
        XCTAssertEqual(IOSTranscriptFrame.index(position:1.5,cues:cues),0)
        XCTAssertEqual(IOSTranscriptFrame.progress(position:1.5,cue:cues[0]),0.5)
        follow.toggleEnabled();XCTAssertTrue(follow.shouldFollow)
        follow.following=false;follow.setEnabled(false);follow.toggleEnabled();XCTAssertTrue(follow.shouldFollow)
        XCTAssertEqual(try UserStore.allowedSettings.sorted().map { try store.setting($0) },before)
        XCTAssertTrue(IOSTranscriptFollowState().enabled,"A new page session defaults on")
    }
    func testTranscriptTitleRemovedAndCurrentBothLanguagesUseExactHighlightBlue() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        let model=IOSAppModel(dataDirectory:root,cacheDirectory:root.appendingPathComponent("Cache"))
        model.playback.freezeClockForPreview()
        let en=SRTParser.parse("1\n00:00:01,000 --> 00:00:02,000\nOne sentence")
        let zh=SRTParser.parse("1\n00:00:01,000 --> 00:00:02,000\n第一句")
        let color=UIColor(LingoPalette.light.playerCurrentText)
        var red:CGFloat=0,green:CGFloat=0,blue:CGFloat=0,alpha:CGFloat=0
        XCTAssertTrue(color.getRed(&red,green:&green,blue:&blue,alpha:&alpha))
        XCTAssertEqual(red,0);XCTAssertEqual(green,109/255,accuracy:0.000001);XCTAssertEqual(blue,186/255,accuracy:0.000001);XCTAssertEqual(alpha,1)
        for cues in [SubtitleTimeline.merge(english:en,chinese:[]),SubtitleTimeline.merge(english:[],chinese:zh)] {
            model.playback.cues=cues
            for position in [0.0,1.5] {
                model.playback.clock.position=position
                let renderer=ImageRenderer(content:IOSTranscriptRow(cue:cues[0],index:0,coordinator:model.playback).environmentObject(model).frame(width:320))
                let pixels=try rgba(XCTUnwrap(renderer.uiImage))
                var highlightBlue=0
                for offset in stride(from:0,to:pixels.bytes.count,by:4) {
                    let r=Int(pixels.bytes[offset]),g=Int(pixels.bytes[offset+1]),b=Int(pixels.bytes[offset+2])
                    if r<=1 && abs(g-109)<=1 && abs(b-186)<=1 && pixels.bytes[offset+3]==255 { highlightBlue+=1 }
                }
                if position>0 { XCTAssertGreaterThan(highlightBlue,5) } else { XCTAssertEqual(highlightBlue,0) }
            }
        }
        let repo=URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let source=try String(contentsOf:repo.appendingPathComponent("Sources/LingoholismiOS/PlayerView.swift"),encoding:.utf8)
        XCTAssertFalse(source.contains("Text(\"逐句字幕\")"))
    }
    func testCaptionBackdropIsBlackTranslucentSquareAndHugsText() throws {
        XCTAssertEqual(IOSCaptionBackdrop.cornerRadius,0);XCTAssertEqual(IOSCaptionBackdrop.opacity,0.65)
        let backdrop=ImageRenderer(content:Color.clear.frame(width:80,height:30).modifier(IOSCaptionBackdrop()))
        let pixels=try rgba(XCTUnwrap(backdrop.uiImage))
        for (x,y) in [(0,0),(pixels.width-1,0),(0,pixels.height-1),(pixels.width-1,pixels.height-1)] {
            let offset=(y*pixels.width+x)*4
            XCTAssertEqual(Array(pixels.bytes[offset..<offset+3]),[0,0,0]);XCTAssertLessThanOrEqual(abs(Int(pixels.bytes[offset+3])-166),2)
        }
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        let model=IOSAppModel(dataDirectory:root,cacheDirectory:root.appendingPathComponent("Cache"))
        model.playback.freezeClockForPreview();model.playback.cues=layoutCues();model.playback.clock.position=1.5
        let render=ImageRenderer(content:IOSCurrentSubtitle(coordinator:model.playback).environmentObject(model).frame(width:320,height:160,alignment:.bottom))
        let actual=try rgba(XCTUnwrap(render.uiImage))
        var columns=Set<Int>()
        for offset in stride(from:0,to:actual.bytes.count,by:4) where actual.bytes[offset]<3 && actual.bytes[offset+1]<3 && actual.bytes[offset+2]<3 && actual.bytes[offset+3]>150 { columns.insert((offset/4)%actual.width) }
        XCTAssertGreaterThan(columns.count,20);XCTAssertLessThan(columns.count,actual.width*3/4,"Short text backing must not span the video width")
    }

    func testCaptionLinesCenterIndependentlyWithOrdinalAboveText() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        let model=IOSAppModel(dataDirectory:root,cacheDirectory:root.appendingPathComponent("Cache"))
        model.playback.freezeClockForPreview();model.playback.cues=layoutCues();model.playback.clock.position=1.5
        for width in [320,760] {
            let renderer=ImageRenderer(content:IOSCurrentSubtitle(coordinator:model.playback).environmentObject(model).frame(width:CGFloat(width),height:160,alignment:.bottom))
            let rendered=try XCTUnwrap(renderer.uiImage),pixels=try rgba(rendered)
            let capture=FileManager.default.temporaryDirectory.appendingPathComponent("Lingoholism-Fix3-Caption-\(width).png")
            try rendered.pngData()?.write(to:capture);print("Caption alignment capture: \(capture.path)")
            var minX=pixels.width,maxX=0,minY=pixels.height
            for offset in stride(from:0,to:pixels.bytes.count,by:4) where pixels.bytes[offset]<3 && pixels.bytes[offset+1]<3 && pixels.bytes[offset+2]<3 && pixels.bytes[offset+3]>150 {
                let x=(offset/4)%pixels.width,y=(offset/4)/pixels.width
                minX=min(minX,x);maxX=max(maxX,x);minY=min(minY,y)
            }
            XCTAssertLessThan(minX,maxX)
            let center=Double(minX+maxX+1)/2
            XCTAssertEqual(center,Double(pixels.width)/2,accuracy:1,"Text backing centers without an inline ordinal offset")
            let lines=whiteLineBounds(pixels,fromY:minY)
            XCTAssertEqual(lines.count,2)
            for line in lines { XCTAssertEqual(Double(line.minX+line.maxX+1)/2,center,accuracy:3,"Each language centers independently") }
            let badge=whiteLineBounds(pixels,fromY:0,toY:minY)
            XCTAssertFalse(badge.isEmpty,"Ordinal is independently above the text block")
            if let badge=badge.first { XCTAssertLessThanOrEqual(badge.minX,minX+8) }
        }
    }
    private func whiteLineBounds(_ pixels: (bytes:[UInt8],width:Int,height:Int),fromY:Int=0,toY:Int?=nil) -> [(minX:Int,maxX:Int,lastY:Int)] {
        var bands:[(minX:Int,maxX:Int,lastY:Int)]=[]
        for y in fromY..<(toY ?? pixels.height) {
            var start=pixels.width,end=0
            for x in 0..<pixels.width {
                let o=(y*pixels.width+x)*4
                if pixels.bytes[o]>240 && pixels.bytes[o+1]>240 && pixels.bytes[o+2]>240 && pixels.bytes[o+3]>240 { start=min(start,x);end=max(end,x) }
            }
            guard start<pixels.width else { continue }
            if let last=bands.last,y-last.lastY<=3 { bands[bands.count-1]=(min(last.minX,start),max(last.maxX,end),y) }
            else { bands.append((start,end,y)) }
        }
        return bands
    }
    func testMediaWordFlowCentersEveryWrappedEnglishLine() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        let model=IOSAppModel(dataDirectory:root,cacheDirectory:root.appendingPathComponent("Cache"))
        let cue=try XCTUnwrap(SubtitleTimeline.merge(english:SRTParser.parse("1\n00:00:01,000 --> 00:00:02,000\nOne sentence with a shorter last line"),chinese:[]).first)
        let renderer=ImageRenderer(content:IOSSubtitleWords(cue:cue,style:.media).environmentObject(model).frame(width:160))
        let lines=whiteLineBounds(try rgba(XCTUnwrap(renderer.uiImage)))
        XCTAssertGreaterThanOrEqual(lines.count,2)
        for line in lines { XCTAssertEqual(Double(line.minX+line.maxX+1)/2,80,accuracy:4) }
    }
    func testFullscreenControlsBackingIsBlackTranslucent() throws {
        XCTAssertEqual(IOSFullscreenControlsBackdrop.opacity,0.65)
        let renderer=ImageRenderer(content:Color.clear.frame(width:320,height:96).modifier(IOSFullscreenControlsBackdrop()))
        let pixels=try rgba(XCTUnwrap(renderer.uiImage))
        for (x,y) in [(0,0),(pixels.width/2,pixels.height/2),(pixels.width-1,pixels.height-1)] {
            let o=(y*pixels.width+x)*4
            XCTAssertEqual(Array(pixels.bytes[o..<o+3]),[0,0,0]);XCTAssertLessThanOrEqual(abs(Int(pixels.bytes[o+3])-166),2)
        }
    }
    func testFullscreenSafeAreaEdgesAreBlackAndPlayerFillsViewport() async throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        let model=IOSAppModel(dataDirectory:root,cacheDirectory:root.appendingPathComponent("Cache"))
        model.playback.freezeClockForPreview()
        let panel=IOSVideoPanel(coordinator:model.playback,fullscreen:true,chrome:IOSVideoControlsState(),exit:{},onBack:{},openSettings:{},transcriptState:IOSTranscriptFollowState(),showingTranscript:.constant(false)).modifier(IOSFullscreenBackground()).environmentObject(model)
        let host=UIHostingController(rootView:panel)
        host.additionalSafeAreaInsets=UIEdgeInsets(top:12,left:48,bottom:16,right:48)
        let window=UIWindow(frame:CGRect(x:0,y:0,width:760,height:360))
        window.rootViewController=host;window.isHidden=false
        defer { window.isHidden=true;window.rootViewController=nil }
        host.view.frame=window.bounds;host.view.layoutIfNeeded()
        try await Task.sleep(for:.milliseconds(150));host.view.layoutIfNeeded()
        XCTAssertGreaterThan(host.view.safeAreaInsets.left,0)
        func descendants(_ view:UIView) -> [UIView] { [view]+view.subviews.flatMap { descendants($0) } }
        let surface=try XCTUnwrap(descendants(host.view).first { $0.layer is AVPlayerLayer })
        let frame=host.view.convert(surface.bounds,from:surface)
        XCTAssertEqual(frame.minX,0,accuracy:1);XCTAssertEqual(frame.minY,0,accuracy:1)
        XCTAssertEqual(frame.maxX,host.view.bounds.width,accuracy:1);XCTAssertEqual(frame.maxY,host.view.bounds.height,accuracy:1)
        let image=UIGraphicsImageRenderer(size:host.view.bounds.size).image { _ in host.view.drawHierarchy(in:host.view.bounds,afterScreenUpdates:true) }
        let pixels=try rgba(image)
        for (x,y) in [(0,0),(pixels.width-1,0),(0,pixels.height-1),(pixels.width-1,pixels.height-1),(2,pixels.height/2),(pixels.width-3,pixels.height/2)] {
            let o=(y*pixels.width+x)*4
            XCTAssertEqual(Array(pixels.bytes[o..<o+4]),[0,0,0,255],"Fullscreen safety/letterbox edges must be opaque black")
        }
    }
    func testVideoOverlayIdleTapAndPauseShareOneVisibilityRule() {
        var time=0.0
        let chrome=IOSVideoControlsState(now:{time})
        chrome.playing(true)
        chrome.expire(at:2.999);XCTAssertTrue(chrome.visible)
        chrome.expire(at:3);XCTAssertFalse(chrome.visible)
        time=4;chrome.interact() // The shared portrait/fullscreen video tap action.
        XCTAssertTrue(chrome.visible);XCTAssertEqual(chrome.deadline,7)
        time=6;chrome.interact();XCTAssertEqual(chrome.deadline,9)
        chrome.expire(at:7);XCTAssertTrue(chrome.visible)
        chrome.expire(at:9);XCTAssertFalse(chrome.visible)
        chrome.playing(false);XCTAssertTrue(chrome.visible);XCTAssertNil(chrome.deadline)
        chrome.expire(at:100);XCTAssertTrue(chrome.visible)
        chrome.interact();chrome.expire(at:1000);XCTAssertTrue(chrome.visible)
    }

    func testFix3WordBlankSpaceDoesNotResolveToLastWord() {
        let frames=[0:CGRect(x:0,y:0,width:30,height:20),4:CGRect(x:35,y:0,width:40,height:20),9:CGRect(x:0,y:24,width:15,height:20)]
        XCTAssertNil(IOSWordHitTarget.closest(to:CGPoint(x:240,y:10),frames:frames))
        XCTAssertNil(IOSWordHitTarget.closest(to:CGPoint(x:90,y:34),frames:frames))
        XCTAssertEqual(IOSWordHitTarget.closest(to:CGPoint(x:75,y:10),frames:frames),4)
        XCTAssertEqual(IOSWordHitTarget.closest(to:CGPoint(x:76,y:10),frames:frames),4)
    }
    func testFix3PauseFreezesPresentationAndResumeContinues() async throws {
        let view=IOSProgressFillView(frame:CGRect(x:0,y:0,width:200,height:48))
        let host=UIViewController(),window=UIWindow(windowScene:try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene))
        window.rootViewController=host;window.makeKeyAndVisible();host.view.addSubview(view)
        view.layoutIfNeeded();try await Task.sleep(for:.milliseconds(50))
        defer { window.isHidden=true;window.rootViewController=nil }
        view.configure(fraction:0.25,remaining:1.5,playing:true,base:.white,color:.blue)
        try await Task.sleep(for:.milliseconds(160))
        let before=try XCTUnwrap(view.fill.presentation()).bounds.width
        XCTAssertGreaterThan(before,55)
        view.configure(fraction:0.25,remaining:1.5,playing:false,base:.white,color:.blue)
        let frozen=view.fill.bounds.width
        XCTAssertGreaterThanOrEqual(frozen,before-1,"Pause must retain the visible interpolated width")
        XCTAssertNil(view.fill.animation(forKey:"cue-progress"))
        view.configure(fraction:0.25,remaining:1.5,playing:true,base:.white,color:.blue)
        let resumed=try XCTUnwrap(view.fill.animation(forKey:"cue-progress") as? CABasicAnimation)
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(resumed.fromValue as? Double),Double(frozen)-1)
        print("Fix3 pause width: before=\(before), frozen=\(frozen), resume=\(String(describing:resumed.fromValue))")
    }
    func testFix3UnchangedSnapshotDoesNotRestartFill() async throws {
        let view=IOSProgressFillView(frame:CGRect(x:0,y:0,width:200,height:48))
        let host=UIViewController(),window=UIWindow(windowScene:try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene))
        window.rootViewController=host;window.makeKeyAndVisible();host.view.addSubview(view)
        defer { window.isHidden=true;window.rootViewController=nil }
        view.layoutIfNeeded();try await Task.sleep(for:.milliseconds(50))
        view.configure(fraction:0,remaining:1,playing:true,base:.white,color:.blue)
        let original=try XCTUnwrap(view.fill.animation(forKey:"cue-progress"))
        try await Task.sleep(for:.milliseconds(120))
        let before=try XCTUnwrap(view.fill.presentation()).bounds.width
        XCTAssertGreaterThan(before,10)
        view.configure(fraction:0,remaining:1,playing:true,base:.white,color:.blue)
        let animation=try XCTUnwrap(view.fill.animation(forKey:"cue-progress"))
        XCTAssertEqual(animation.beginTime,original.beginTime,"An unchanged clock snapshot must retain its animation timeline")
        try await Task.sleep(for:.milliseconds(20))
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(view.fill.presentation()).bounds.width,before-1)
    }
    func testFix3FullscreenControlsAreCompactAndWhite() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        let model=IOSAppModel(dataDirectory:root,cacheDirectory:root.appendingPathComponent("Cache"))
        model.playback.freezeClockForPreview();model.playback.cues=layoutCues();model.playback.clock.duration=100
        model.playback.item=ContentItem(id:"fix3",title:"Fix3",kind:.video,source:.local,addedAt:"",mediaKey:"fix3")
        for fullscreen in [false,true] {
            let renderer=ImageRenderer(content:IOSPlaybackControls(coordinator:model.playback,chrome:fullscreen ? IOSVideoControlsState() : nil,fullscreenExit:fullscreen ? {} : nil).environmentObject(model).padding(.horizontal,20).background(Color.black).frame(width:760))
            let image=try XCTUnwrap(renderer.uiImage),pixels=try rgba(image)
            let capture=FileManager.default.temporaryDirectory.appendingPathComponent("Lingoholism-I5Fix3-controls-\(fullscreen).png")
            try image.pngData()?.write(to:capture);print("Fix3 controls capture: \(capture.path), size=\(image.size)")
            if fullscreen {
                XCTAssertLessThanOrEqual(image.size.height,72)
                var blue=0,white=0
                for o in stride(from:0,to:pixels.bytes.count,by:4) {
                    if pixels.bytes[o+2]>100 && Int(pixels.bytes[o+2])>Int(pixels.bytes[o])+30 { blue+=1 }
                    if pixels.bytes[o]>230 && pixels.bytes[o+1]>230 && pixels.bytes[o+2]>230 { white+=1 }
                }
                XCTAssertEqual(blue,0);XCTAssertGreaterThan(white,100)
            }
        }
    }

    func testFix3TranscriptHoldAllowsExplicitToggleAndKeepsPanelIndependent() {
        let chrome=IOSVideoControlsState(now:{0})
        chrome.playing(true);chrome.holding(true,reason:"transcript")
        chrome.toggle();XCTAssertFalse(chrome.visible)
        chrome.toggle();XCTAssertTrue(chrome.visible)
        chrome.expire(at:100);XCTAssertTrue(chrome.visible,"The panel's existing automatic-hide hold remains")
        chrome.holding(true,reason:"scrub");chrome.toggle();XCTAssertTrue(chrome.visible)
        chrome.playing(false);chrome.toggle();XCTAssertTrue(chrome.visible)
    }
    func testFix3SeekAndPauseKeepHostedRowsContinuous() async throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:root) }
        let url=root.appendingPathComponent("audio.wav");try IOSFoundationTests().wave(url)
        var data=try Data(contentsOf:url);data.append(Data(count:9*16000))
        var riff=UInt32(data.count-8).littleEndian,pcm=UInt32(data.count-44).littleEndian
        withUnsafeBytes(of:&riff) { data.replaceSubrange(4..<8,with:$0) };withUnsafeBytes(of:&pcm) { data.replaceSubrange(40..<44,with:$0) };try data.write(to:url)
        let model=IOSAppModel(dataDirectory:root.appendingPathComponent("User"),cacheDirectory:root.appendingPathComponent("Cache")),coordinator=model.playback
        let en="1\n00:00:00,000 --> 00:00:03,000\nOne sentence\n\n2\n00:00:03,000 --> 00:00:06,000\nNext sentence\n\n3\n00:00:06,000 --> 00:00:09,000\nLast sentence"
        await coordinator.load(ContentItem(id:"fix3-seek",title:"Fix3 seek",kind:.audio,source:.local,addedAt:"",mediaKey:url.path,durationMs:10000),store:nil,rate:1,onSave:{},resolve:{PlaybackMedia(url:url,english:en)})
        defer { coordinator.unload() }
        for _ in 0..<100 where coordinator.clock.seeking || coordinator.player.currentItem?.status != .readyToPlay { try await Task.sleep(for:.milliseconds(10)) }
        let content=VStack { ForEach(Array(coordinator.cues.enumerated()),id:\.offset) { index,cue in IOSTranscriptRow(cue:cue,index:index,coordinator:coordinator) } }.environmentObject(model).frame(width:300)
        let host=UIHostingController(rootView:content),window=UIWindow(windowScene:try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene))
        window.rootViewController=host;window.makeKeyAndVisible();host.view.frame=window.bounds;host.view.layoutIfNeeded()
        defer { window.isHidden=true;window.rootViewController=nil }
        func descendants(_ v:UIView)->[UIView] { [v]+v.subviews.flatMap { descendants($0) } }
        try await Task.sleep(for:.milliseconds(100))
        let fills=descendants(host.view).compactMap { $0 as? IOSProgressFillView }.sorted { host.view.convert($0.bounds,from:$0).minY < host.view.convert($1.bounds,from:$1).minY }
        XCTAssertEqual(fills.count,3);guard fills.count == 3 else { return }
        coordinator.play();try await Task.sleep(for:.milliseconds(250))
        var samples=["target,index,sample,width,position,seeking"]
        for index in [1,0,1,2,1] {
            let target=Double(coordinator.cues[index].startMs)/1000,revision=coordinator.clock.seekRevision
            coordinator.seek(target)
            XCTAssertTrue(coordinator.clock.seeking);XCTAssertEqual(coordinator.clock.seekRevision,revision+1)
            var previous: CGFloat=0
            for sample in 0..<18 {
                try await Task.sleep(for:.milliseconds(10))
                let width=fills[index].fill.presentation()?.bounds.width ?? fills[index].fill.bounds.width
                samples.append("\(target),\(index),\(sample),\(width),\(coordinator.clock.position),\(coordinator.clock.seeking)")
                if sample>1 { XCTAssertGreaterThanOrEqual(width,previous-1,"Arriving row must not jump backwards") }
                XCTAssertLessThan(width,45,"Fill must begin at the target, not the old playback position")
                for other in fills.indices where other != index {
                    let otherWidth=fills[other].fill.presentation()?.bounds.width ?? fills[other].fill.bounds.width
                    samples.append("\(target),\(other),\(sample),\(otherWidth),\(coordinator.clock.position),\(coordinator.clock.seeking)")
                    // SwiftUI commits the new row state on its next display frame.
                    if sample>1 { XCTAssertLessThanOrEqual(otherWidth,1,"Departing row must stay cleared after the state commit") }
                }
                previous=width
            }
            XCTAssertFalse(coordinator.clock.seeking)
        }
        let index=try XCTUnwrap(IOSTranscriptFrame.index(position:coordinator.clock.position,cues:coordinator.cues))
        let before=fills[index].fill.presentation()?.bounds.width ?? fills[index].fill.bounds.width
        coordinator.pause();try await Task.sleep(for:.milliseconds(30))
        let frozen=fills[index].fill.bounds.width;XCTAssertGreaterThanOrEqual(frozen,before-1)
        coordinator.play();try await Task.sleep(for:.milliseconds(50))
        XCTAssertGreaterThanOrEqual(fills[index].fill.presentation()?.bounds.width ?? 0,frozen-1)
        let attachment=XCTAttachment(string:samples.joined(separator:"\n"));attachment.name="Fix3-seek-layer-samples.csv";attachment.lifetime = .keepAlways;add(attachment)
        print("Fix3 hosted rows: 5 seeks, 90 layer samples; pause before=\(before), frozen=\(frozen)")
    }

    func testFix3NativeFullscreenControlsAreWhiteAndBackdropReachesBothEdges() async throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        let model=IOSAppModel(dataDirectory:root,cacheDirectory:root.appendingPathComponent("Cache"))
        model.playback.freezeClockForPreview();model.playback.cues=layoutCues();model.playback.clock.position=1.5;model.playback.clock.duration=100
        model.playback.item=ContentItem(id:"fix3-native",title:"Native controls",kind:.video,source:.local,addedAt:"",mediaKey:"")
        let panel=IOSVideoPanel(coordinator:model.playback,fullscreen:true,chrome:IOSVideoControlsState(),exit:{},onBack:{},openSettings:{},transcriptState:IOSTranscriptFollowState(),showingTranscript:.constant(false)).modifier(IOSFullscreenBackground()).environmentObject(model)
        let host=UIHostingController(rootView:panel),window=UIWindow(frame:CGRect(x:0,y:0,width:760,height:360))
        host.additionalSafeAreaInsets=UIEdgeInsets(top:12,left:48,bottom:16,right:48)
        window.rootViewController=host;window.makeKeyAndVisible();host.view.frame=window.bounds;host.view.layoutIfNeeded()
        defer { window.isHidden=true;window.rootViewController=nil }
        try await Task.sleep(for:.milliseconds(100))
        func descendants(_ view:UIView)->[UIView] { [view]+view.subviews.flatMap { descendants($0) } }
        let slider=try XCTUnwrap(descendants(host.view).first { $0 is UISlider } as? UISlider)
        let tint=slider.tintColor.resolvedColor(with:host.traitCollection)
        var red:CGFloat=0,green:CGFloat=0,blue:CGFloat=0,alpha:CGFloat=0
        XCTAssertTrue(tint.getRed(&red,green:&green,blue:&blue,alpha:&alpha))
        XCTAssertEqual(red,1,accuracy:0.01);XCTAssertEqual(green,1,accuracy:0.01);XCTAssertEqual(blue,1,accuracy:0.01)
        // A white test surface makes a translucent black backing distinguishable
        // from black letterboxing, including at forced horizontal safe-area edges.
        let surface=try XCTUnwrap(descendants(host.view).first { $0.layer is AVPlayerLayer });surface.backgroundColor = .white
        try await Task.sleep(for:.milliseconds(50))
        let image=UIGraphicsImageRenderer(size:host.view.bounds.size).image { _ in host.view.drawHierarchy(in:host.view.bounds,afterScreenUpdates:true) }
        let pixels=try rgba(image),scale=CGFloat(pixels.width)/host.view.bounds.width
        let y=Int((host.view.bounds.height-host.view.safeAreaInsets.bottom-4)*scale)
        var edgePixels=[[UInt8]]()
        for x in [2,24,pixels.width/2,pixels.width-25,pixels.width-3] {
            let o=(y*pixels.width+x)*4,pixel=Array(pixels.bytes[o..<o+3]);edgePixels.append(pixel)
            for channel in pixel { XCTAssertGreaterThan(Int(channel),20);XCTAssertLessThan(Int(channel),120,"An uncovered white safe-area edge would be 255") }
            XCTAssertEqual(Int(pixel[0]),Int(pixel[1]),accuracy:1);XCTAssertEqual(Int(pixel[1]),Int(pixel[2]),accuracy:1)
        }
        for pixel in edgePixels { XCTAssertEqual(Int(pixel[0]),Int(edgePixels[2][0]),accuracy:12,"Edges and center have the same translucent backing, including the existing shadow") }
        let attachment=XCTAttachment(image:image);attachment.name="Fix3-native-fullscreen-white-surface";attachment.lifetime = .keepAlways;add(attachment)
        print("Fix3 native slider tint=\(tint), bottom edge pixels=\(edgePixels), safeArea=\(host.view.safeAreaInsets)")
    }

}
