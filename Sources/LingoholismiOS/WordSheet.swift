import SwiftUI
import AVFoundation
import LingoCore

@MainActor final class WordSpeech: ObservableObject {
    let synthesizer=AVSpeechSynthesizer()
    func speak(_ word: String) {
        synthesizer.stopSpeaking(at:.immediate)
        let utterance=AVSpeechUtterance(string:word);utterance.voice=AVSpeechSynthesisVoice(language:"en-US");synthesizer.speak(utterance)
    }
}
struct IOSWordSheet: View {
    @EnvironmentObject private var model: IOSAppModel
    @Environment(\.lingoTheme) private var theme
    @ObservedObject var lookup: PlayerLookupSession
    @StateObject private var speech=WordSpeech()
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:LingoSpacing.sectionVertical) {
                    HStack(alignment:.top) {
                        VStack(alignment:.leading,spacing:LingoSpacing.grid) {
                            Text(lookup.lemma).font(.largeTitle.bold())
                            if let word=lookup.definition,!word.phonetic.isEmpty { Text(word.phonetic).foregroundStyle(theme.textSecondary) }
                        }
                        Spacer()
                        Button { speech.speak(lookup.lemma) } label: { Image(systemName:"speaker.wave.2").font(.title3).frame(minWidth:44,minHeight:44).contentShape(Rectangle()) }.buttonStyle(.plain).foregroundStyle(theme.brandText).accessibilityLabel("朗读单词")
                    }
                    if lookup.loading { ProgressView("正在查询本机词典…").tint(theme.brandText) }
                    else if let word=lookup.definition {
                        VStack(alignment:.leading,spacing:LingoSpacing.elementGap) {
                            if !word.partOfSpeech.isEmpty { Text(word.partOfSpeech).font(.subheadline.bold()).foregroundStyle(theme.brandText) }
                            if !word.chinese.isEmpty { Text(word.chinese) }
                            if !word.english.isEmpty { Text(word.english).foregroundStyle(theme.textSecondary) }
                        }
                    } else { Text("ECDICT 未找到该词条；可保存原词和语境。").foregroundStyle(theme.textSecondary) }
                    if let cue=lookup.cue {
                        VStack(alignment:.leading,spacing:LingoSpacing.elementGap) {
                            LingoHairline().padding(.bottom,LingoSpacing.elementGap)
                            Text("来源原句").font(.subheadline.weight(.semibold))
                            Text(cue.english)
                            if !cue.chinese.isEmpty { Text(cue.chinese).foregroundStyle(theme.textSecondary) }
                            Text(playerTime(Double(cue.startMs)/1000)).font(.caption.monospacedDigit()).foregroundStyle(theme.textSecondary)
                        }
                    }
                    VStack(alignment:.leading,spacing:LingoSpacing.elementGap) {
                        Button { Task { await lookup.explain() } } label: { Label("AI 语境解释",systemImage:"sparkles") }.buttonStyle(LingoButtonStyle()).disabled(lookup.loading || lookup.ai == .loading)
                        switch lookup.ai {
                        case .idle: Text("按需解释当前词在精确原句中的含义。").font(.caption).foregroundStyle(theme.textSecondary)
                        case .loading: ProgressView("正在解释…").tint(theme.brandText)
                        case .noKey: Text("请先在设置保存此设备的 DeepSeek Key。").foregroundStyle(theme.textSecondary)
                        case .failed(let text): Text(text).foregroundStyle(theme.danger)
                        case .ready(let text,let cached): Text(text);if cached { Label("已缓存",systemImage:"internaldrive").font(.caption).foregroundStyle(theme.textSecondary) }
                        }
                    }
                    Button { lookup.save();model.snapshot() } label: { Label(lookup.saved ? "已加入生词本" : "加入生词本",systemImage:lookup.saved ? "checkmark.circle.fill" : "plus") }.buttonStyle(LingoButtonStyle(primary:true,fill:true)).disabled(lookup.loading || lookup.saved)
                    if let error=lookup.error { Text(error).foregroundStyle(theme.danger) }
                }.padding(LingoSpacing.pageHorizontal).textSelection(.enabled)
            }.background(theme.surface).foregroundStyle(theme.textPrimary)
                .navigationTitle("词典").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement:.confirmationAction) { Button("完成") { lookup.close() }.frame(minHeight:44) } }
        }.presentationDetents([.medium,.large]).presentationDragIndicator(.visible).presentationCornerRadius(LingoRadius.sheet)
    }
}
