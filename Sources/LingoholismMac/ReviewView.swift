import SwiftUI
import LingoCore

struct ReviewView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var session: ReviewSession
    private let timer=Timer.publish(every:30,on:.main,in:.common).autoconnect()
    var body: some View {
        VStack(alignment:.leading,spacing:LingoSpacing.s5) {
            PageHeading(title:"今日复习",subtitle:"用间隔重复，让每个新学的表达真正留在记忆里。")
            VStack(spacing:LingoSpacing.s4) {
                HStack { Text("剩余 \(session.queue.count) 个");Spacer();Text("本轮已复习 \(session.finished) / \(session.total)").foregroundStyle(LingoColors.textSecondary) }
                ProgressView(value:Double(session.finished),total:Double(max(1,session.total))).tint(LingoColors.brand).accessibilityLabel("复习进度").accessibilityValue("\(session.finished) / \(session.total)")
                ScrollView {
                    if let error=session.error ?? model.vocabularyError {
                        StatePanel(state:.error,title:"复习暂时不可用",detail:error,actionTitle:"重试",action:{ session.start(model:model,restart:true) })
                    } else if let word=session.current {
                        SurfaceCard {
                            VStack(spacing:LingoSpacing.s5) {
                                WordIdentity(word:word,large:true).padding(.vertical,LingoSpacing.s5)
                                if session.revealed {
                                    WordAnswer(word:word)
                                    if model.canReplay(word) { OriginalAudioButton(word:word) }
                                } else {
                                    Button("显示答案  Space") { session.revealed=true }.buttonStyle(LingoButtonStyle(primary:true)).accessibilityLabel("显示答案，空格键")
                                }
                            }.frame(maxWidth:.infinity)
                        }
                    } else {
                        StatePanel(title:session.finished>0 ? "本轮复习完成" : "今天没有待复习词汇",detail:summary,actionTitle:"去学习",action:{ model.route = .library })
                        if model.due>0 { Button("复习新到期词条（\(model.due)）") { session.start(model:model,restart:true) }.buttonStyle(LingoButtonStyle(primary:true)) }
                    }
                }
                if let word=session.current {
                    if session.revealed {
                        HStack(spacing:LingoSpacing.s3) {
                            ForEach(Array(ReviewRating.allCases.enumerated()),id:\.element) { index,rating in
                                Button { session.grade(rating,model:model) } label: {
                                    VStack(spacing:LingoSpacing.s2) {
                                        Text("\(index+1)  \(rating.rawValue.capitalized)").font(LingoTypography.cardTitle)
                                        Text(intervalLabel(SRSScheduler().nextInterval(state:word.review,rating:rating))).font(LingoTypography.supporting)
                                    }.frame(maxWidth:.infinity).padding(.vertical,LingoSpacing.s3)
                                }.buttonStyle(LingoButtonStyle()).accessibilityLabel("\(rating.rawValue.capitalized)，下次 \(intervalLabel(SRSScheduler().nextInterval(state:word.review,rating:rating)))")
                            }
                        }
                    }
                    Text(session.revealed ? "按 1–4 评分；评分后按新的间隔安排下次复习。" : "先回忆词义，再揭示答案。揭示后才可评分。").font(LingoTypography.supporting).foregroundStyle(LingoColors.textSecondary)
                }
            }.frame(maxWidth:620).frame(maxWidth:.infinity)

        }.padding(LingoSpacing.s8)
            .task { model.refreshVocabulary();session.start(model:model) }
            .onReceive(timer) { _ in model.refreshVocabulary() }
            .background(ReviewKeyboard(session:session,model:model))
    }
    private var summary: String {
        let today=model.todayReview
        return "今日已复习 \(today?.words ?? 0) 个词，评分 \(today?.ratings ?? 0) 次。短间隔重学词条到期后会再次进入队列。"
    }
}
func intervalLabel(_ seconds: TimeInterval) -> String {
    if seconds<3600 { return "\(max(1,Int((seconds/60).rounded()))) 分钟" }
    if seconds<86400 { return String(format:"%.1f 小时",seconds/3600) }
    return String(format:"%.1f 天",seconds/86400)
}
private struct ReviewKeyboard: NSViewRepresentable {
    let session: ReviewSession
    let model: AppModel
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> NSView {
        let view=NSView()
        context.coordinator.monitor=NSEvent.addLocalMonitorForEvents(matching:.keyDown) { [weak view] event in
            guard let window=view?.window,event.window === window,window.attachedSheet == nil,model.route == .review,!event.isARepeat else { return event }
            if window.firstResponder is NSTextView || window.firstResponder is NSTextField { return event }
            if let input=window.firstResponder as? NSTextInputClient,input.hasMarkedText() { return event }
            guard event.modifierFlags.intersection([.command,.control,.option,.shift]).isEmpty,session.current != nil else { return event }
            if event.keyCode == 49 { session.revealed=true;return nil }
            if session.revealed,let digit=Int(event.charactersIgnoringModifiers ?? ""),(1...4).contains(digit) { session.grade(ReviewRating.allCases[digit-1],model:model);return nil }
            return event
        }
        return view
    }
    func updateNSView(_ nsView: NSView,context: Context) {}
    static func dismantleNSView(_ nsView: NSView,coordinator: Coordinator) { if let monitor=coordinator.monitor { NSEvent.removeMonitor(monitor) } }
    final class Coordinator { var monitor: Any? }
}
