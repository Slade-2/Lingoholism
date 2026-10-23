import SwiftUI
import LingoCore

struct IOSManualWordSheet: View {
    @EnvironmentObject private var model: IOSAppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.lingoTheme) private var theme
    @State private var query=""
    @State private var message="输入英文单词或短语，从本地词典查询。"
    @State private var definition: WordDefinition?
    @State private var loading=false
    @StateObject private var speech=WordSpeech()
    private var existing: Bool { definition.map { value in model.vocabulary.contains { $0.lemma == DictionaryService.normalize(value.word) } } ?? false }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:LingoSpacing.cardGap) {
                    TextField("英文单词或短语",text:$query).textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.search)
                        .padding(LingoSpacing.cardPadding).frame(minHeight:LingoControl.searchFieldHeight).background(theme.surface,in:RoundedRectangle(cornerRadius:LingoRadius.field))
                    if let word=definition {
                        VStack(alignment:.leading,spacing:LingoSpacing.cardGap) {
                            HStack { Text(word.word).font(.largeTitle.bold());Spacer();Button("发音",systemImage:"speaker.wave.2") { speech.speak(word.word) }.buttonStyle(LingoButtonStyle()) }
                            Text([word.partOfSpeech,word.phonetic].filter{!$0.isEmpty}.joined(separator:" · ")).foregroundStyle(theme.textSecondary)
                            Text(word.chinese);Text(word.english).foregroundStyle(theme.textSecondary)
                        }.lingoCard()
                    } else if loading { ProgressView("正在查词…").tint(theme.brandText) }
                    else { Text(message).foregroundStyle(theme.textSecondary) }
                    Button(existing ? "已收录" : "加入生词本") {
                        guard let definition else { return }
                        do { try model.addWord(definition,displayForm:query);dismiss() } catch { message=error.localizedDescription }
                    }.buttonStyle(LingoButtonStyle(primary:true)).disabled(definition == nil || existing || loading)
                    if definition != nil,!message.isEmpty { Text(message).font(.caption).foregroundStyle(theme.textSecondary) }
                }.padding(LingoSpacing.pageHorizontal)
            }.background(theme.canvas).foregroundStyle(theme.textPrimary).navigationTitle("添加单词").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement:.cancellationAction) { Button("关闭") { dismiss() }.frame(minHeight:44) } }
                .task(id:query) {
                    definition=nil;loading=true
                    do {
                        try await Task.sleep(for:.milliseconds(200));try Task.checkCancellation()
                        guard let dictionary=model.dictionary else { throw LingoError.message("词典资源缺失，请重新构建 App。") }
                        let result=try await dictionary.lookup(query);try Task.checkCancellation();definition=result
                        message=query.isEmpty ? "输入英文单词或短语，从本地词典查询。" : result == nil ? "本机 ECDICT 未找到该词条。" : ""
                    } catch is CancellationError { return }
                    catch { message=error.localizedDescription }
                    loading=false
                }
        }
    }
}
