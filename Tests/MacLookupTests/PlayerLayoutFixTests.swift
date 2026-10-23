import XCTest
import SwiftUI
import AVFoundation
import AVKit
import LingoCore
@testable import LingoVisualQA

@MainActor final class PlayerLayoutFixTests: XCTestCase {
    private func directory() throws -> URL {
        let path=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:path,withIntermediateDirectories:true)
        addTeardownBlock { try? FileManager.default.removeItem(at:path) }
        return path
    }
    private func model(_ root: URL) -> AppModel {
        AppModel(dataDirectory:root,lookup:WordLookupModel(loadSecrets:{ ServiceSecrets() }))
    }
    func testSplitDragIsMonotonicInStableCoordinatesAcrossBothLimits() {
        let width: CGFloat=900,start: CGFloat=600
        let drag=PlayerSplitDrag(width:width,fraction:1.0/3,pointerX:start)
        let positions: [CGFloat]=stride(from:720,through:420,by:-10).map { $0 }
        let fractions=positions.map { drag.fraction(at:$0) }
        for (a,b) in zip(fractions,fractions.dropFirst()) { XCTAssertLessThanOrEqual(a,b) }
        XCTAssertEqual(fractions.first,0.25);XCTAssertEqual(fractions.last,0.5)
        for (x,fraction) in zip(positions,fractions) {
            XCTAssertEqual(width*(1-fraction),min(675,max(450,x)),accuracy:0.000001)
        }
        let reverse=positions.reversed().map { drag.fraction(at:$0) }
        XCTAssertEqual(reverse,Array(fractions.reversed()))
        print("F3 drag sequence",zip(positions,fractions).map { String(format:"%.0f:%.6f",Double($0),$1) }.joined(separator:","))
    }
    func testSplitDragPreservesGrabOffsetAndPersistsExactRelease() throws {
        let root=try directory(),model=model(root)
        let width: CGFloat=900,start=width*(1-model.transcriptFraction)+3
        let drag=PlayerSplitDrag(width:width,fraction:model.transcriptFraction,pointerX:start)
        for x in [start,start-30,start-80,start-30,start+60,start] {
            XCTAssertEqual(drag.fraction(at:x),AppModel.clampedTranscriptFraction(1.0/3-Double((x-start)/width)),accuracy:0.000001)
            XCTAssertNil(try model.store?.setting("mac.transcript.fraction"))
        }
        let released=drag.fraction(at:start-47)
        model.setTranscriptFraction(released)
        XCTAssertEqual(self.model(root).transcriptFraction,released)
        XCTAssertEqual(Double(try XCTUnwrap(model.store?.setting("mac.transcript.fraction"))),released)
    }
    func testSidebarCollapsePersistsAcrossRoutesAndReopening() throws {
        let root=try directory(),suite=UUID().uuidString,defaults=try XCTUnwrap(UserDefaults(suiteName:suite))
        defer { defaults.removePersistentDomain(forName:suite) }
        let model=AppModel(dataDirectory:root,preferences:defaults)
        XCTAssertFalse(model.sidebarCollapsed)
        model.toggleSidebar()
        for route in Route.allCases { model.route=route;XCTAssertTrue(model.sidebarCollapsed) }
        let reopened=AppModel(dataDirectory:root,preferences:defaults)
        XCTAssertTrue(reopened.sidebarCollapsed)
        reopened.toggleSidebar();XCTAssertFalse(AppModel(dataDirectory:root,preferences:defaults).sidebarCollapsed)
    }
    func testSidebarBrandUsesRepositoryAppIcon() throws {
        let root=URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let icon=try XCTUnwrap(AppBrandIcon.resourceURL)
        XCTAssertEqual(try Data(contentsOf:icon),try Data(contentsOf:root.appendingPathComponent("Resources/Lingoholism.icns")))
        XCTAssertNotNil(NSImage(contentsOf:icon))
    }
    func testTranscriptStaysBilingualWithPlayerCaptionsOffAndExtendsBelowVideo() async throws {
        let root=try directory(),model=model(root)
        let en="We figure out why.",zh="我们想明白原因。"
        for kind in [LingoCore.LibraryItem.Kind.video,.audio] {
            let item=ContentItem(id:UUID().uuidString,title:"Layout fixture",kind:kind,source:.local,addedAt:"",mediaKey:"")
            model.selectedMedia=item;model.playback.item=item
            model.playback.cues=SubtitleTimeline.merge(english:SRTParser.parse("1\n00:00:00,000 --> 00:00:05,000\n"+en),chinese:SRTParser.parse("1\n00:00:00,000 --> 00:00:05,000\n"+zh))
            model.setSubtitleMode(.off)
            let host=NSHostingView(rootView:PlayerPage(audio:kind == .audio).environmentObject(model))
            host.sizingOptions=[]
            let window=NSWindow(contentRect:NSRect(x:0,y:0,width:900,height:650),styleMask:.borderless,backing:.buffered,defer:false)
            window.isReleasedWhenClosed=false;window.contentView=host
            defer { window.close() }
            host.frame=NSRect(x:0,y:0,width:900,height:650);host.layoutSubtreeIfNeeded()
            try await Task.sleep(for:.milliseconds(100));host.layoutSubtreeIfNeeded()
            func descendants(_ view: NSView) -> [NSView] { [view]+view.subviews.flatMap { descendants($0) } }
            let views=descendants(host),texts=views.compactMap { $0 as? TranscriptTextView }
            XCTAssertEqual(Set(texts.map(\.string)),Set([en,zh]))
            let text=try XCTUnwrap(texts.first),scroll=try XCTUnwrap(text.enclosingScrollView)
            let transcriptFrame=host.convert(scroll.bounds,from:scroll)
            XCTAssertGreaterThan(transcriptFrame.maxY,620)
            if kind == .video {
                let surface=try XCTUnwrap(views.compactMap { $0 as? AVPlayerView }.first)
                XCTAssertGreaterThan(transcriptFrame.maxY,host.convert(surface.bounds,from:surface).maxY+50)
            }
        }
    }
}
