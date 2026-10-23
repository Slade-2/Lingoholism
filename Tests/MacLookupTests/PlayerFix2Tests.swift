import XCTest
import SwiftUI
import AppKit
import Security
import LingoCore
@testable import LingoVisualQA

@MainActor final class PlayerFix2Tests: XCTestCase {
    func testControlsFitCompactHeightAtNarrowPlayerWidth() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        let model=AppModel(dataDirectory:root)
        let host=NSHostingView(rootView:PlaybackControls(coordinator:model.playback).environmentObject(model))
        host.frame=NSRect(x:0,y:0,width:360,height:46);host.layoutSubtreeIfNeeded()
        XCTAssertLessThanOrEqual(host.fittingSize.height,48)
        XCTAssertLessThanOrEqual(host.fittingSize.width,360)
    }
    func testFollowAnimationOnlyAppliesToSequentialPlayback() {
        XCTAssertTrue(TranscriptFollowMotion.animate(from:2,to:3,playing:true))
        for (a,b,playing) in [(nil,3,true),(2,nil,true),(2,5,true),(3,2,true),(2,3,false)] as [(Int?,Int?,Bool)] {
            XCTAssertFalse(TranscriptFollowMotion.animate(from:a,to:b,playing:playing))
        }
        XCTAssertEqual(TranscriptFollowMotion.duration,0.25)
    }
    func testKeychainServiceRequirementPinsExactCertificateAndIdentifier() {
        var requirement:SecRequirement?
        XCTAssertEqual(SecRequirementCreateWithString(MacKeychainStore.requirement as CFString,[],&requirement),errSecSuccess)
        XCTAssertNotNil(requirement)
        XCTAssertTrue(MacKeychainStore.requirement.contains("identifier \"com.slade2.lingoholism.keychain\""))
        XCTAssertTrue(MacKeychainStore.requirement.contains("certificate leaf = H\"0EEE41C8B2328176C2A3AE2A1E805F97BD274857\""))
    }
    func testHostedTranscriptReceivesRealHitTestingAndMouseDrag() async throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        let model=AppModel(dataDirectory:root,lookup:WordLookupModel(loadSecrets:{ServiceSecrets()}))
        let en="We figure out why.",zh="我们一起学习英语。"
        model.playback.cues=SubtitleTimeline.merge(english:SRTParser.parse("1\n00:00:00,000 --> 00:00:05,000\n"+en),chinese:SRTParser.parse("1\n00:00:00,000 --> 00:00:05,000\n"+zh))
        let host=NSHostingView(rootView:TranscriptView(coordinator:model.playback).environmentObject(model))
        host.sizingOptions=[]
        let window=NSWindow(contentRect:NSRect(x:0,y:0,width:400,height:500),styleMask:.titled,backing:.buffered,defer:false)
        window.isReleasedWhenClosed=false;window.isMovableByWindowBackground=true;window.contentView=host
        defer { window.close() }
        host.frame=NSRect(x:0,y:0,width:400,height:500);host.layoutSubtreeIfNeeded()
        try await Task.sleep(for:.milliseconds(100));host.layoutSubtreeIfNeeded()
        func descendants(_ view:NSView)->[NSView] { [view]+view.subviews.flatMap { descendants($0) } }
        let texts=descendants(host).compactMap { $0 as? TranscriptTextView }
        XCTAssertEqual(texts.count,2)
        for text in texts {
            let manager=try XCTUnwrap(text.layoutManager),container=try XCTUnwrap(text.textContainer)
            func point(_ char:Int)->NSPoint {
                let glyph=manager.glyphRange(forCharacterRange:NSRange(location:char,length:1),actualCharacterRange:nil)
                let rect=manager.boundingRect(forGlyphRange:glyph,in:container)
                return NSPoint(x:rect.minX+1,y:rect.midY)
            }
            XCTAssertFalse(text.mouseDownCanMoveWindow)
            let originBefore=text.convert(NSPoint.zero,to:nil)
            let a=point(0),b=point((text.string as NSString).length-2)
            let hit=host.hitTest(host.superview!.convert(a,from:text))
            XCTAssertTrue(hit === text,"Actual hosted pointer must reach native text")
            func event(_ type:NSEvent.EventType,_ p:NSPoint)throws->NSEvent {
                try XCTUnwrap(NSEvent.mouseEvent(with:type,location:text.convert(p,to:nil),modifierFlags:[],timestamp:0,windowNumber:window.windowNumber,context:nil,eventNumber:0,clickCount:1,pressure:1))
            }
            NSApp.postEvent(try event(.leftMouseUp,b),atStart:true)
            NSApp.postEvent(try event(.leftMouseDragged,b),atStart:true)
            hit?.mouseDown(with:try event(.leftMouseDown,a))
            XCTAssertEqual(text.convert(NSPoint.zero,to:nil).y,originBefore.y,accuracy:0.001)
            print("HOSTED DRAG",text.string,text.selectedRange())
            XCTAssertTrue(window.firstResponder === text)
            XCTAssertGreaterThan(text.selectedRange().length,3)
            let board=NSPasteboard.withUniqueName();defer { board.releaseGlobally() }
            XCTAssertTrue(text.writeSelection(to:board,types:text.writablePasteboardTypes))
            XCTAssertEqual(board.string(forType:.string),(text.string as NSString).substring(with:text.selectedRange()))
        }
    }
}
