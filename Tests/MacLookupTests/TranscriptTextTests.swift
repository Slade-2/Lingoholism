import XCTest
import AppKit
import LingoCore
@testable import LingoVisualQA

@MainActor final class TranscriptTextTests: XCTestCase {
    private func view(_ text: String,english: Bool=true,width: CGFloat=130) -> TranscriptTextView {
        let view=TranscriptTextView()
        view.frame=NSRect(x:0,y:0,width:width,height:400)
        view.configure(text:text,english:english,highlighted:nil)
        view.textContainer?.containerSize=NSSize(width:width,height:400)
        view.layoutManager?.ensureLayout(for:view.textContainer!)
        return view
    }
    private func point(_ index: Int,in view: TranscriptTextView) throws -> NSPoint {
        let manager=try XCTUnwrap(view.layoutManager),container=try XCTUnwrap(view.textContainer)
        let glyphs=manager.glyphRange(forCharacterRange:NSRange(location:index,length:1),actualCharacterRange:nil)
        let rect=manager.boundingRect(forGlyphRange:glyphs,in:container)
        return NSPoint(x:rect.midX,y:rect.midY)
    }
    func testClickResolvesExactWordUTF16AndWhitespaceDoesNotLookup() throws {
        let text="It's a real date.",view=view(text),tokens=SubtitleTokenizer.tokens(text).filter(\.isWord)
        var clicked: [Int]=[]
        view.selectWord={ offset,_ in clicked.append(offset) }
        for token in tokens {
            let point=try point(token.id,in:view)
            view.pointerDown(at:point);view.pointerUp(at:point)
        }
        XCTAssertEqual(clicked,tokens.map(\.id))
        let space=try point(4,in:view)
        view.pointerDown(at:space);view.pointerUp(at:space)
        XCTAssertEqual(clicked.count,tokens.count)
        XCTAssertNil(view.word(at:NSPoint(x:120,y:300)))
    }
    func testEnglishWrappedDragPreservesSelectionDuringHighlightAndCopiesWithoutLookup() throws {
        let text="It's a real date. We figure out why.",view=view(text,width:100)
        var lookups=0,selections=0,seeks=0
        view.selectWord={ _,_ in lookups+=1 };view.selectionStarted={ selections+=1 }
        view.activateSentence={ seeks+=1 }
        let start=try point(0,in:view),end=try point(25,in:view)
        XCTAssertGreaterThan(end.y,start.y)
        view.pointerDown(at:start);view.pointerDragged(to:end);view.pointerUp(at:end)
        XCTAssertEqual(lookups,0);XCTAssertEqual(selections,1);XCTAssertEqual(seeks,0)
        let range=view.selectedRange();XCTAssertGreaterThan(range.length,15)
        view.configure(text:text,english:true,highlighted:NSRange(location:5,length:1))
        XCTAssertEqual(view.selectedRange(),range)
        let board=NSPasteboard.withUniqueName();defer { board.releaseGlobally() }
        XCTAssertTrue(view.writeSelection(to:board,types:view.writablePasteboardTypes))
        XCTAssertEqual(board.string(forType:.string),(text as NSString).substring(with:range))
    }
    func testChineseReverseDragCopiesNativeSelectionWithoutLookup() throws {
        let text="我们一起学习英语。\n这是一段中文字幕。",view=view(text,english:false,width:100)
        var lookups=0,seeks=0;view.selectWord={ _,_ in lookups+=1 };view.activateSentence={ seeks+=1 }
        let a=try point(2,in:view),b=try point(16,in:view)
        view.pointerDown(at:b);view.pointerDragged(to:a);view.pointerUp(at:a)
        let range=view.selectedRange();XCTAssertGreaterThan(range.length,5);XCTAssertEqual(lookups,0);XCTAssertEqual(seeks,0)
        let board=NSPasteboard.withUniqueName();defer { board.releaseGlobally() }
        XCTAssertTrue(view.writeSelection(to:board,types:view.writablePasteboardTypes))
        XCTAssertEqual(board.string(forType:.string),(text as NSString).substring(with:range))
        view.pointerDown(at:a);view.pointerUp(at:a);XCTAssertEqual(seeks,1)
    }
    func testNativeMouseEventTrackingSeparatesClickFromDrag() throws {
        let view=view("We figure out why.",width:130)
        let window=NSWindow(contentRect:view.frame,styleMask:.borderless,backing:.buffered,defer:false)
        window.isReleasedWhenClosed=false;window.contentView=view
        defer { window.close() }
        var offsets: [Int]=[],seeks=0
        view.selectWord={ offset,_ in offsets.append(offset) };view.activateSentence={ seeks+=1 }
        func event(_ type: NSEvent.EventType,_ point: NSPoint) throws -> NSEvent {
            try XCTUnwrap(NSEvent.mouseEvent(with:type,location:view.convert(point,to:nil),modifierFlags:[],timestamp:0,windowNumber:window.windowNumber,context:nil,eventNumber:0,clickCount:1,pressure:1))
        }
        let a=try point(3,in:view),b=try point(15,in:view)
        NSApp.postEvent(try event(.leftMouseUp,a),atStart:true)
        view.mouseDown(with:try event(.leftMouseDown,a))
        XCTAssertEqual(offsets,[3])
        NSApp.postEvent(try event(.leftMouseUp,b),atStart:true)
        NSApp.postEvent(try event(.leftMouseDragged,b),atStart:true)
        view.mouseDown(with:try event(.leftMouseDown,a))
        XCTAssertEqual(offsets,[3]);XCTAssertEqual(seeks,0)
        XCTAssertGreaterThan(view.selectedRange().length,5)
        // Even a tiny native drag event is selection intent, never a lookup click.
        let tiny=NSPoint(x:a.x+1,y:a.y)
        NSApp.postEvent(try event(.leftMouseUp,tiny),atStart:true)
        NSApp.postEvent(try event(.leftMouseDragged,tiny),atStart:true)
        view.mouseDown(with:try event(.leftMouseDown,a))
        XCTAssertEqual(offsets,[3]);XCTAssertEqual(seeks,0)
    }
}
