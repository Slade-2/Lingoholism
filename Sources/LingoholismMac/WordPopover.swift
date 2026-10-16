import SwiftUI
import LingoCore

// A wrapping layout keeps original punctuation and spaces, while each word remains a native button.
private struct SubtitleLineBreak: LayoutValueKey { static let defaultValue=false }
struct SubtitleFlow: Layout {
    var centered=false
    func sizeThatFits(proposal: ProposedViewSize,subviews: Subviews,cache: inout ()) -> CGSize { arrange(proposal.width ?? 600,subviews).size }
    func placeSubviews(in bounds: CGRect,proposal: ProposedViewSize,subviews: Subviews,cache: inout ()) {
        let result=arrange(bounds.width,subviews)
        for (index,point) in result.points.enumerated() { subviews[index].place(at:CGPoint(x:bounds.minX+point.x,y:bounds.minY+point.y),proposal:.unspecified) }
    }
    private func arrange(_ width: CGFloat,_ views: Subviews) -> (size:CGSize,points:[CGPoint]) {
        var x:CGFloat=0,y:CGFloat=0,line:CGFloat=0,points:[CGPoint]=[],lineStart=0
        func finishLine() {
            if centered { for index in lineStart..<points.count { points[index].x+=max(0,(width-x)/2) } }
            lineStart=points.count
        }
        for view in views {
            if view[SubtitleLineBreak.self] { finishLine();x=0;y+=line;line=0;points.append(CGPoint(x:0,y:y));lineStart=points.count;continue }
            let size=view.sizeThatFits(.unspecified)
            if x>0 && x+size.width>width { finishLine();x=0;y+=line;line=0 }
            points.append(CGPoint(x:x,y:y));x+=size.width;line=max(line,size.height)
        }
        finishLine()
        return (CGSize(width:width,height:y+line),points)
    }
}
struct SubtitleWords: View {
    @EnvironmentObject var model: AppModel
    let cue: BilingualCue
    let location: String
    var overlay=false
    var body: some View { SubtitleWordContent(lookup:model.lookup,cue:cue,location:location,overlay:overlay).environmentObject(model) }
}
private struct SubtitleWordContent: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var lookup: WordLookupModel
    let cue: BilingualCue
    let location: String
    let overlay: Bool
    var body: some View {
        SubtitleFlow(centered:overlay) {
            ForEach(SubtitleTokenizer.tokens(cue.english)) { token in
                if token.isWord {
                    SubtitleWord(lookup:lookup,cue:cue,token:token,location:location,overlay:overlay)
                } else { Text(token.text).font(overlay ? LingoTypography.subtitleEn : LingoTypography.body).allowsHitTesting(false).layoutValue(key:SubtitleLineBreak.self,value:token.text.contains("\n")) }
            }
        }.onDisappear { if lookup.anchor?.hasPrefix(location+":"+cue.id+":") == true { lookup.close() } }
    }
}
struct SubtitleWord: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var lookup: WordLookupModel
    let cue: BilingualCue
    let token: SubtitleToken
    let location: String
    let overlay: Bool
    @State private var hovering=false
    @FocusState private var wordFocus: Bool
    private var identity: String { location+":"+cue.id+":"+String(token.id) }
    private var selected: Bool { lookup.anchor != nil && lookup.cue?.id == cue.id && NSLocationInRange(token.id,lookup.range) }
    var body: some View {
        Button { lookup.select(anchor:identity,cue:cue,offset:token.id,model:model) } label: {
            Text(token.text).font(overlay ? LingoTypography.subtitleEn : LingoTypography.body)
                .foregroundStyle(selected ? LingoColors.brandText : overlay ? LingoColors.surface : LingoColors.textPrimary)
                .background(selected || hovering ? LingoColors.brandSoft : .clear)
                .clipShape(RoundedRectangle(cornerRadius:LingoRadius.control)).contentShape(Rectangle())
        }.buttonStyle(.plain).focusable().focused($wordFocus).onHover { hovering=$0 }
            
            .background {
                if lookup.anchor == identity {
                    GeometryReader { proxy in Color.clear.preference(key:WordAnchorKey.self,value:proxy.frame(in:.named("word-player"))) }
                }
            }.accessibilityRepresentation {
                Button(token.text+"，查看单词解释") { lookup.select(anchor:identity,cue:cue,offset:token.id,model:model) }.accessibilityLabel(Text(verbatim:token.text+"，查看单词解释")).accessibilityValue(Text(verbatim:token.text))
            }.onChange(of:lookup.anchor) { old,new in
                if old == identity && new == nil && NSApp.currentEvent?.type == .keyDown { wordFocus=true }
            }

    }
}
struct WordPopover: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var lookup: WordLookupModel
    var detail=false
    @FocusState private var closeFocused: Bool
    @AccessibilityFocusState private var headingFocused: Bool
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:LingoSpacing.s3) {
                HStack(alignment:.top) {
                    VStack(alignment:.leading,spacing:LingoSpacing.s1) {
                        Text(lookup.lemma).font(LingoTypography.popoverWord).accessibilityAddTraits(.isHeader).accessibilityFocused($headingFocused)
                        Text(lookup.definition?.phonetic ?? "").font(LingoTypography.supporting)
                    }
                    Spacer(minLength:0)
                    Button { lookup.speak() } label: { Image(systemName:"speaker.wave.2").frame(width:26,height:26).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel("美式发音")
                    if !detail { Button { lookup.close() } label: { Image(systemName:"xmark").frame(width:26,height:26).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel("关闭单词解释").focusable().focused($closeFocused) }
                }
                if lookup.loading { Text("正在查询本地词典…").foregroundStyle(LingoColors.textSecondary) }
                else if let error=lookup.dictionaryError { Text(error);Button("重试词典") { lookup.retry(model:model) } }
                else if let definition=lookup.definition {
                    Text(definition.partOfSpeech.isEmpty ? "词性未提供" : definition.partOfSpeech).font(LingoTypography.caption).foregroundStyle(LingoColors.brandText).padding(LingoSpacing.s1).background(LingoColors.brandSoft).clipShape(Capsule())
                    Text(definition.chinese.isEmpty ? "暂无中文释义" : definition.chinese)
                    Text(definition.english.isEmpty ? "暂无英文释义" : definition.english).foregroundStyle(LingoColors.textSecondary)
                } else { Text("暂无完整释义，仍可保存原词与原句。");Button("重试词典") { lookup.retry(model:model) } }
                Divider()
                Text("DeepSeek · 本句语境解释").font(LingoTypography.cardTitle)
                aiSection
                Divider()
                if let cue=lookup.cue {
                    Text(highlighted(cue.english)).textSelection(.enabled)
                    if !cue.chinese.isEmpty { Text(cue.chinese).foregroundStyle(LingoColors.textSecondary) }
                }
                if let error=lookup.saveError { Text(error).foregroundStyle(LingoColors.danger) }
                Button(lookup.saved ? "已收录" : "加入生词本") { lookup.save(model:model) }.buttonStyle(LingoButtonStyle(primary:true)).disabled(lookup.saved || lookup.loading)
                if lookup.saved { Text("已保存到本地生词本").font(LingoTypography.caption).foregroundStyle(LingoColors.success) }
                if !detail { Button("查看详情") { lookup.showDetails=true;lookup.close() }.buttonStyle(LingoButtonStyle()) }
            }.font(LingoTypography.body).padding(LingoLayout.popoverPadding)
        }.frame(width:detail ? nil : LingoLayout.wordPopoverWidth).frame(maxHeight:detail ? .infinity : LingoLayout.wordPopoverMaxHeight)
            .background(LingoColors.surface).onExitCommand { lookup.close() }
            .task { if !detail { await Task.yield();closeFocused=true;headingFocused=true } }
    }
    @ViewBuilder private var aiSection: some View {
        switch lookup.ai {
        case .idle: Text("选择单词后解释当前字幕句。")
        case .loading: Text("正在解释本句含义…")
        case .ready(let text,let cached):
            if cached { Text("来自本地缓存").font(LingoTypography.caption).foregroundStyle(LingoColors.brandText) }
            Text(text).textSelection(.enabled)
        case .noKey: Text("未配置 DeepSeek Key，词典仍可使用。");Button("重试") { lookup.explain(model:model) }
        case .offline: Text("当前离线，词典仍可使用。");Button("重试") { lookup.explain(model:model) }
        case .failed(let message): Text(message);Button("重试") { lookup.explain(model:model) }
        }
    }
    private func highlighted(_ sentence: String) -> AttributedString {
        let text=NSMutableAttributedString(string:sentence)
        if lookup.range.location+lookup.range.length<=text.length { text.addAttribute(.foregroundColor,value:NSColor(LingoColors.brandText),range:lookup.range) }
        return AttributedString(text)
    }
}

struct WordAnchorKey: PreferenceKey {
    static var defaultValue: CGRect? = nil
    static func reduce(value: inout CGRect?,nextValue: () -> CGRect?) { value=nextValue() ?? value }
}
struct WordPopoverLayer: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var lookup: WordLookupModel
    let anchor: CGRect?
    var body: some View {
        GeometryReader { proxy in
            if lookup.anchor != nil,let anchor {
                let width=LingoLayout.wordPopoverWidth
                let placement=Self.placement(anchor:anchor,size:proxy.size)
                let height=placement.frame.height,x=placement.frame.midX,y=placement.frame.midY,above=placement.above
                WordPopover(lookup:lookup).frame(width:width,height:height)
                    .clipShape(RoundedRectangle(cornerRadius:LingoRadius.window))
                    .overlay(RoundedRectangle(cornerRadius:LingoRadius.window).stroke(LingoColors.border,lineWidth:1))
                    .shadow(color:LingoColors.textPrimary.opacity(0.18),radius:25,x:0,y:20)
                    .overlay(alignment:above ? .bottom : .top) {
                        PopoverArrow(up:!above).fill(LingoColors.surface).frame(width:16,height:9)
                            .offset(x:min(max(anchor.midX-x,-width/2+24),width/2-24),y:above ? 8 : -8)
                    }
                    .background(PopoverDismissObserver { lookup.close() })
                    .position(x:x,y:y)
            }
        }
    }
    static func placement(anchor: CGRect,size: CGSize) -> (frame:CGRect,above:Bool) {
        let width=LingoLayout.wordPopoverWidth,height=min(LingoLayout.wordPopoverMaxHeight,size.height-2*LingoLayout.safeEdge)
        let x=min(max(anchor.midX,width/2+LingoLayout.safeEdge),size.width-width/2-LingoLayout.safeEdge)
        let above=anchor.minY-height-12>=LingoLayout.safeEdge
        let y=min(max(above ? anchor.minY-12-height/2 : anchor.maxY+12+height/2,height/2+LingoLayout.safeEdge),size.height-height/2-LingoLayout.safeEdge)
        return (CGRect(x:x-width/2,y:y-height/2,width:width,height:height),above)
    }

}
private struct PopoverArrow: Shape {
    let up: Bool
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to:CGPoint(x:0,y:up ? rect.maxY : 0));path.addLine(to:CGPoint(x:rect.midX,y:up ? 0 : rect.maxY));path.addLine(to:CGPoint(x:rect.maxX,y:up ? rect.maxY : 0));path.closeSubpath()
        }
    }
}
private struct PopoverDismissObserver: NSViewRepresentable {
    let close: () -> Void
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> NSView {
        let view=NSView()
        context.coordinator.monitor=NSEvent.addLocalMonitorForEvents(matching:[.leftMouseDown,.rightMouseDown,.keyDown]) { [weak view] event in
            guard let view,event.window === view.window else { return event }
            if event.type == .keyDown { if event.keyCode == 53 { close();return nil } }
            else if !view.bounds.contains(view.convert(event.locationInWindow,from:nil)) { close() }
            return event
        };return view
    }
    func updateNSView(_ nsView: NSView,context: Context) {}
    static func dismantleNSView(_ nsView: NSView,coordinator: Coordinator) { if let monitor=coordinator.monitor { NSEvent.removeMonitor(monitor) } }
    final class Coordinator { var monitor: Any? }
}
