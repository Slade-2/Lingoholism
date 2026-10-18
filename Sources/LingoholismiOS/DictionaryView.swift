import SwiftUI
import LingoCore

struct VocabularyEntryView: View {
    @EnvironmentObject private var model: IOSAppModel
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:LingoSpacing.sectionVertical) {
                Text("本机已收录 \(model.words) 词").font(.title2.bold())
                NavigationLink { DictionaryValidationView() } label: { Label("查词验证 · ECDICT",systemImage:"magnifyingglass") }.buttonStyle(LingoButtonStyle(primary:true))
                EmptyState(title:"词汇本",detail:"完整词汇管理与复习将在 I3 接入。现在可查阅随 App 打包的同一份 ECDICT 只读词典。",symbol:"book")
            }.padding(LingoSpacing.pageHorizontal)
        }.navigationTitle("词汇本")
    }
}
struct DictionaryValidationView: View {
    @EnvironmentObject private var model: IOSAppModel
    @Environment(\.lingoTheme) private var theme
    @State private var query=""
    @State private var definition: WordDefinition?
    @State private var message=""
    @State private var loading=false
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:LingoSpacing.sectionVertical) {
                VStack(alignment:.leading,spacing:LingoSpacing.cardGap) {
                    TextField("输入英文单词或短语",text:$query).textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.search)
                        .padding(LingoSpacing.cardPadding).frame(minHeight:LingoControl.searchFieldHeight)
                        .background(theme.surfaceSubtle,in:RoundedRectangle(cornerRadius:LingoRadius.field)).onSubmit { search() }
                        .accessibilityLabel("英文单词或短语")
                    Button(loading ? "正在查询…" : "查询") { search() }.buttonStyle(LingoButtonStyle(primary:true)).disabled(loading || query.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                    Text(model.dictionaryVersion).font(.caption).foregroundStyle(theme.textSecondary)
                }.lingoCard()
                if let word=definition {
                    VStack(alignment:.leading,spacing:LingoSpacing.cardGap) {
                        Text(word.word).font(.largeTitle.bold())
                        if !word.phonetic.isEmpty { Text(word.phonetic).foregroundStyle(theme.textSecondary) }
                        if !word.partOfSpeech.isEmpty { Text(word.partOfSpeech).foregroundStyle(theme.brandText) }
                        if !word.chinese.isEmpty { Text(word.chinese) }
                        if !word.english.isEmpty { Text(word.english).foregroundStyle(theme.textSecondary) }
                    }.textSelection(.enabled).lingoCard()
                }
                if !message.isEmpty { Text(message).foregroundStyle(theme.textSecondary).lingoCard() }
            }.padding(LingoSpacing.pageHorizontal)
        }.background(theme.canvas).foregroundStyle(theme.textPrimary).navigationTitle("查词验证").navigationBarTitleDisplayMode(.inline)
    }
    private func search() {
        guard !loading else { return }
        let word=query.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !word.isEmpty else { return }
        loading=true;definition=nil;message=""
        Task {
            defer { loading=false }
            do {
                guard let dictionary=model.dictionary else { throw LingoError.message("词典资源缺失，请重新构建 App。") }
                definition=try await dictionary.lookup(word)
                if definition == nil { message="本机 ECDICT 未找到该词条。" }
            } catch { message=error.localizedDescription }
        }
    }
}
