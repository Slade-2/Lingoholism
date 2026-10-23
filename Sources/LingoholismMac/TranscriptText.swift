import SwiftUI
import LingoCore

/// The transcript uses native text selection; the video overlay keeps its existing word buttons.
struct TranscriptText: View {
    @EnvironmentObject var model: AppModel
    let cue: BilingualCue
    let english: Bool
    let location: String
    let selectionStarted: () -> Void
    var body: some View {
        TranscriptTextContent(lookup:model.lookup,cue:cue,english:english,location:location,selectionStarted:selectionStarted)
    }
}

private struct TranscriptTextContent: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var lookup: WordLookupModel
    let cue: BilingualCue
    let english: Bool
    let location: String
    let selectionStarted: () -> Void
    @State private var wordRect: CGRect?
    private var prefix: String { location+":"+cue.id+":" }
    var body: some View {
        NativeTranscriptText(text:english ? cue.english : cue.chinese,english:english,
            highlighted:english && lookup.cue?.id == cue.id && lookup.anchor != nil ? lookup.range :
                english && lookup.hoverPreview?.cueID == cue.id ? lookup.hoverPreview?.range : nil,
            select:{ offset,rect in
                wordRect=rect;lookup.select(anchor:prefix+String(offset),cue:cue,offset:offset,model:model)
            },activateSentence:{ model.playback.seek(Double(cue.startMs)/1000) },hover:{ offset,rect in
                if let offset {
                    wordRect=rect;lookup.hover(anchor:prefix+String(offset),cue:cue,offset:offset,model:model)
                } else if let preview=lookup.hoverPreview,preview.anchor.hasPrefix(prefix) { lookup.leaveHoverWord(preview.anchor) }
            },region:{ lookup.hoverRegionChanged(location+":"+cue.id,inside:$0) },selectionStarted:{
                selectionStarted();lookup.hideHover()
            })
            .background {
                if english,(lookup.anchor?.hasPrefix(prefix) == true || lookup.hoverPreview?.anchor.hasPrefix(prefix) == true),let wordRect {
                    GeometryReader { proxy in
                        Color.clear.preference(key:WordAnchorKey.self,value:wordRect.offsetBy(dx:proxy.frame(in:.named("word-player")).minX,dy:proxy.frame(in:.named("word-player")).minY))
                    }
                }
            }.onDisappear {
                if lookup.anchor?.hasPrefix(prefix) == true { lookup.close() }
                if lookup.hoverPreview?.anchor.hasPrefix(prefix) == true { lookup.hideHover() }
            }
    }
}

private struct NativeTranscriptText: NSViewRepresentable {
    let text: String
    let english: Bool
    let highlighted: NSRange?
    let select: (Int,CGRect) -> Void
    let activateSentence: () -> Void
    let hover: (Int?,CGRect?) -> Void
    let region: (Bool) -> Void
    let selectionStarted: () -> Void
    func makeNSView(context: Context) -> TranscriptTextView { TranscriptTextView() }
    func updateNSView(_ view: TranscriptTextView,context: Context) {
        view.configure(text:text,english:english,highlighted:highlighted)
        view.selectWord=select;view.activateSentence=activateSentence;view.hoverWord=hover;view.hoverRegion=region;view.selectionStarted=selectionStarted
    }
    func sizeThatFits(_ proposal: ProposedViewSize,nsView: TranscriptTextView,context: Context) -> CGSize? {
        let width=max(1,proposal.width ?? 300)
        nsView.textContainer?.containerSize=NSSize(width:width,height:CGFloat.greatestFiniteMagnitude)
        nsView.layoutManager?.ensureLayout(for:nsView.textContainer!)
        return CGSize(width:width,height:ceil(nsView.layoutManager?.usedRect(for:nsView.textContainer!).height ?? 0))
    }
}

/// A single pointer owner arbitrates clicks and drags before calling the existing lookup model.
/// NSTextView retains keyboard selection, Cmd+C, UTF-16 offsets and wrapped-line layout.
final class TranscriptTextView: NSTextView {
    var selectWord: (Int,CGRect) -> Void = { _,_ in }
    var activateSentence: () -> Void = {}
    var hoverWord: (Int?,CGRect?) -> Void = { _,_ in }
    var hoverRegion: (Bool) -> Void = { _ in }
    var selectionStarted: () -> Void = {}
    private var tokens: [SubtitleToken]=[]
    private var tracking: NSTrackingArea?
    private var downPoint=NSPoint.zero
    private var selectionAnchor=0
    private var dragged=false
    private var lastHover: Int?
    override init(frame: NSRect,textContainer: NSTextContainer?) {
        super.init(frame:frame,textContainer:textContainer)
        isEditable=false;isSelectable=true;isRichText=false;drawsBackground=false
        textContainerInset = .zero;self.textContainer?.lineFragmentPadding=0
        isVerticallyResizable=true;isHorizontallyResizable=false
        self.textContainer?.widthTracksTextView=true
        setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
    }
    convenience init() {
        // Explicit TextKit 1 stack: a nil container may choose TextKit 2 and has no NSLayoutManager.
        let storage=NSTextStorage(),manager=NSLayoutManager()
        storage.addLayoutManager(manager)
        let container=NSTextContainer(size:NSSize(width:300,height:CGFloat.greatestFiniteMagnitude))
        manager.addTextContainer(container)
        self.init(frame:.zero,textContainer:container)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    func configure(text: String,english: Bool,highlighted: NSRange?) {
        if string != text { string=text;setSelectedRange(NSRange(location:0,length:0)) }
        tokens=english ? SubtitleTokenizer.tokens(text).filter(\.isWord) : []
        let range=NSRange(location:0,length:(text as NSString).length)
        let paragraph=NSMutableParagraphStyle();paragraph.lineSpacing=4
        textStorage?.setAttributes([.font:NSFont.systemFont(ofSize:english ? 15 : 12,weight:english ? .semibold : .regular),
            .foregroundColor:NSColor(english ? LingoColors.textPrimary : LingoColors.textSecondary),.paragraphStyle:paragraph],range:range)
        if let highlighted,highlighted.location+highlighted.length<=range.length {
            textStorage?.addAttributes([.foregroundColor:NSColor(LingoColors.brandText),.backgroundColor:NSColor(LingoColors.brandSoft)],range:highlighted)
        }
        selectedTextAttributes=[.backgroundColor:NSColor(LingoColors.brandSoft),.foregroundColor:NSColor(LingoColors.brandText)]
        // Native text accessibility plus a lookup action for every English token.
        setAccessibilityCustomActions(tokens.map { token in
            NSAccessibilityCustomAction(name:"查词 "+token.text,handler:{ [weak self] in
                guard let self else { return false }
                self.selectWord(token.id,self.rect(for:token));return true
            })
        })
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area=NSTrackingArea(rect:.zero,options:[.mouseMoved,.mouseEnteredAndExited,.activeInKeyWindow,.inVisibleRect],owner:self)
        addTrackingArea(area);tracking=area
    }
    override func mouseEntered(with event: NSEvent) { hoverRegion(true) }
    override func mouseExited(with event: NSEvent) { lastHover=nil;hoverWord(nil,nil);hoverRegion(false) }
    override func mouseMoved(with event: NSEvent) {
        let token=word(at:convert(event.locationInWindow,from:nil))
        guard token?.id != lastHover else { return };lastHover=token?.id
        hoverWord(token?.id,token.map { rect(for:$0) })
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        pointerDown(at:convert(event.locationInWindow,from:nil))
        // Consume this gesture ourselves so a completed selection never bubbles into row seek.
        while let next=window?.nextEvent(matching:[.leftMouseDragged,.leftMouseUp],until:.distantFuture,inMode:.eventTracking,dequeue:true) {
            let point=convert(next.locationInWindow,from:nil)
            if next.type == .leftMouseUp { pointerUp(at:point);break }
            pointerDragged(to:point)
            if dragged { autoscroll(with:next) }
        }
    }
    func pointerDown(at point: NSPoint) {
        downPoint=point;dragged=false
        selectionAnchor=characterIndexForInsertion(at:point)
        setSelectedRange(NSRange(location:selectionAnchor,length:0))
    }
    func pointerDragged(to point: NSPoint) {
        if !dragged {
            dragged=true;lastHover=nil;hoverWord(nil,nil);selectionStarted()
        }
        guard dragged else { return }
        let end=characterIndexForInsertion(at:point)
        setSelectedRange(NSRange(location:min(selectionAnchor,end),length:abs(end-selectionAnchor)))
    }
    func pointerUp(at point: NSPoint) {
        if dragged || hypot(point.x-downPoint.x,point.y-downPoint.y)>=3 { pointerDragged(to:point);return }
        if let token=word(at:point) { selectWord(token.id,rect(for:token)) }
        else { activateSentence() }
    }
    func word(at point: NSPoint) -> SubtitleToken? {
        guard let manager=layoutManager,let container=textContainer else { return nil }
        manager.ensureLayout(for:container)
        let glyph=manager.glyphIndex(for:point,in:container)
        guard glyph<manager.numberOfGlyphs,manager.boundingRect(forGlyphRange:NSRange(location:glyph,length:1),in:container).contains(point) else { return nil }
        let offset=manager.characterIndexForGlyph(at:glyph)
        return tokens.first { NSLocationInRange(offset,NSRange(location:$0.id,length:($0.text as NSString).length)) }
    }
    func rect(for token: SubtitleToken) -> CGRect {
        guard let manager=layoutManager,let container=textContainer else { return .zero }
        let glyphs=manager.glyphRange(forCharacterRange:NSRange(location:token.id,length:(token.text as NSString).length),actualCharacterRange:nil)
        return manager.boundingRect(forGlyphRange:glyphs,in:container)
    }
}
