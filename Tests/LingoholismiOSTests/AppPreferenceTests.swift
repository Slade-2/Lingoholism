import XCTest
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
        model.playerEnglish=true;model.playerChinese=false
        XCTAssertFalse(model.english);XCTAssertTrue(model.chinese)
        XCTAssertEqual(try store.setting("player.subtitle.en"),"true")
        XCTAssertEqual(try store.setting("player.subtitle.zh"),"false")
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
        state.holding(false);XCTAssertEqual(state.deadline,3)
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

}
