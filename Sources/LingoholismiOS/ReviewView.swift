import SwiftUI
import LingoCore

struct IOSReviewView: View {
    @EnvironmentObject private var model: IOSAppModel
    @Environment(\.lingoTheme) private var theme
    @ObservedObject var session: ReviewSessionState
    let vocabulary: () -> Void
    let learn: () -> Void
    let replay: (VocabularyRecord) -> Void
    var body: some View {
        VStack(alignment:.leading,spacing:LingoSpacing.cardGap) {
            HStack { Text("今日复习").font(.title2.bold());Spacer();Text("连续学习 \(model.statistics.streak) 天").font(.subheadline).foregroundStyle(theme.textSecondary) }
            Text("本轮已复习 \(session.finished) / \(session.total) · 当前到期 \(model.due)").font(.subheadline)
            ProgressView(value:Double(session.finished),total:Double(max(1,session.total))).tint(theme.brandText).accessibilityLabel("复习进度").accessibilityValue("\(session.finished) / \(session.total)")
            ScrollView {
                VStack(alignment:.leading,spacing:LingoSpacing.cardGap) {
                    if let error=session.error ?? model.vocabularyError {
                        Text(error).foregroundStyle(theme.danger);Button("重试") { model.startReview(restart:true) }.buttonStyle(LingoButtonStyle())
                    } else if let word=session.current {
                        IOSWordIdentity(word:word).contentShape(Rectangle()).onTapGesture { session.revealed=true }
                        if session.revealed {
                            if model.canReplay(word) { Button("原句回放",systemImage:"play.fill") { replay(word) }.buttonStyle(LingoButtonStyle()) }
                            IOSWordAnswer(word:word)
                            if !word.explanation.isEmpty { Text(word.explanation).lingoCard() }
                            Text("来源 · "+model.sourceTitle(word)).font(.caption).foregroundStyle(theme.textSecondary)
                        } else {
                            Button("显示答案") { session.revealed=true }.buttonStyle(LingoButtonStyle(primary:true)).frame(maxWidth:.infinity)
                            Text("先回忆词义，点卡片或按钮揭示答案。").font(.subheadline).foregroundStyle(theme.textSecondary)
                        }
                    } else {
                        EmptyState(title:session.finished>0 ? "本轮复习完成" : "今天没有待复习词汇",detail:session.finished>0 ? "本轮复习 \(session.finished) 个词 · 用时 \(playerTime(session.elapsed()))" : "新增或到期的词条会在这里出现。",symbol:"checkmark.circle")
                        if model.due>0 { Button("复习新到期词条（\(model.due)）") { model.startReview(restart:true) }.buttonStyle(LingoButtonStyle(primary:true)) }
                        Button("返回词汇本",action:vocabulary).buttonStyle(LingoButtonStyle(primary:true))
                        Button("去学习",action:learn).buttonStyle(LingoButtonStyle())
                    }
                }
            }
            if let word=session.current,session.revealed {
                LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:LingoSpacing.elementGap) {
                    ForEach(ReviewRating.allCases,id:\.self) { rating in
                        Button { model.grade(rating) } label: {
                            VStack(spacing:LingoSpacing.grid) {
                                Text(rating.rawValue.capitalized).font(.headline)
                                Text(reviewInterval(SRSScheduler().nextInterval(state:word.review,rating:rating))).font(.subheadline)
                            }.frame(maxWidth:.infinity).padding(.vertical,LingoSpacing.grid)
                        }.buttonStyle(LingoButtonStyle()).accessibilityIdentifier("review.grade."+rating.rawValue)
                    }
                }
            }
        }.padding(LingoSpacing.pageHorizontal).navigationTitle("复习").navigationBarTitleDisplayMode(.inline)
            .task { model.startReview() }
    }
}
private func reviewInterval(_ seconds: TimeInterval) -> String {
    if seconds<3600 { return "\(max(1,Int((seconds/60).rounded()))) 分钟" }
    if seconds<86400 { return String(format:"%.1f 小时",seconds/3600) }
    return String(format:"%.1f 天",seconds/86400)
}
