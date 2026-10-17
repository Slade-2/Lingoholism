import SwiftUI
import LingoCore

struct VocabularyView: View {
    @EnvironmentObject var model: AppModel
    @State private var filter="全部"
    @State private var query=""
    @State private var search=""
    @State private var searchLemma=""
    @State private var adding=false
    @State private var deleting: VocabularyRecord?
    private var rows: [VocabularyRecord] {
        model.vocabulary.filter { word in
            (filter != "待复习" || word.dueAt<=Date()) && (filter != "星标" || word.starred) &&
            (search.isEmpty || word.lemma == searchLemma || [word.lemma,word.displayForm,word.chinese,word.english].contains { $0.localizedCaseInsensitiveContains(search) })
        }
    }
    private var selected: VocabularyRecord? { model.vocabulary.first { $0.id == model.selectedVocabularyID } }
    var body: some View {
        VStack(alignment:.leading,spacing:LingoSpacing.s5) {
            HStack(alignment:.top) {
                PageHeading(title:"词汇本 Vocabulary",subtitle:"每个单词，都来自一段真实的故事。")
                Button("添加单词") { adding=true }.buttonStyle(LingoButtonStyle(primary:true))
            }
            HStack {
                ChipBar(values:["全部","待复习","星标"],selection:$filter)
                Spacer(minLength:8)
                LingoSearchField(prompt:"搜索词条、词形或释义…",text:$query).frame(maxWidth:260)
            }
            if let error=model.vocabularyError {
                StatePanel(state:.error,title:"词汇本暂时不可用",detail:error,actionTitle:"重试",action:model.refreshVocabulary)
            } else {
                HStack(alignment:.top,spacing:LingoSpacing.s5) {
                    VStack(spacing:0) {
                        if rows.isEmpty {
                            StatePanel(title:model.vocabulary.isEmpty ? "还没有收藏的词汇" : "没有符合条件的词条",detail:model.vocabulary.isEmpty ? "点字幕收藏，或手动添加单词。词汇和复习记录均保存在本机。" : "调整筛选或搜索后再试。",actionTitle:model.vocabulary.isEmpty ? "去学习" : "清除筛选",action:{ if model.vocabulary.isEmpty { model.route = .library } else { filter="全部";query="" } })
                        } else {
                            GeometryReader { geometry in
                            let wide=geometry.size.width>620
                            Table(rows,selection:$model.selectedVocabularyID) {
                                TableColumn("Word") { word in
                                    VStack(alignment:.leading,spacing:4) { Text(word.lemma).font(LingoTypography.cardTitle);Text(word.phonetic).font(LingoTypography.supporting).foregroundStyle(LingoColors.textSecondary) }.frame(height:50,alignment:.leading)
                                }.width(wide ? 140 : 100)
                                TableColumn("Meaning") { Text($0.chinese.isEmpty ? $0.english : $0.chinese).lineLimit(2) }.width(max(64,geometry.size.width-(wide ? 140 : 100)-(wide ? 100 : 65)-58-32-100))
                                TableColumn("Source") { word in Text(sourceTitle(word,model:model)).lineLimit(2).font(LingoTypography.supporting) }.width(wide ? 100 : 65)
                                TableColumn("Added") { Text($0.createdAt.formatted(.dateTime.month().day())).font(LingoTypography.supporting) }.width(58)
                                TableColumn("星标") { word in
                                    Button { model.star(word) } label: { Image(systemName:word.starred ? "star.fill" : "star").foregroundStyle(word.starred ? LingoColors.brandText : LingoColors.textSecondary).frame(width:30,height:40).contentShape(Rectangle()) }.buttonStyle(.borderless).accessibilityLabel("\(word.starred ? "取消星标" : "星标") \(word.lemma)")
                                }.width(32)
                            }.tableStyle(.inset(alternatesRowBackgrounds:false)).accessibilityLabel("生词列表")
                            }
                        }
                    }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.top)
                    ScrollView {
                        VStack(alignment:.leading,spacing:LingoSpacing.s4) {
                            SurfaceCard {
                                VStack(alignment:.leading,spacing:LingoSpacing.s3) {
                                    Text("今日复习").font(LingoTypography.sectionTitle)
                                    Text("\(model.due)").font(LingoTypography.pageTitle)
                                    Text("个单词待巩固").foregroundStyle(LingoColors.textSecondary)
                                    Button("开始复习") { model.route = .review }.buttonStyle(LingoButtonStyle(primary:true))
                                }.frame(maxWidth:.infinity,alignment:.leading)
                            }
                            if let selected {
                                SurfaceCard { VStack(alignment:.leading,spacing:LingoSpacing.s4) {
                                    WordIdentity(word:selected,large:false)
                                    WordAnswer(word:selected)
                                    Text("来源 · \(sourceTitle(selected,model:model))").font(LingoTypography.supporting).foregroundStyle(LingoColors.textSecondary)
                                    Text("下次复习 · \(selected.dueAt.formatted(date:.abbreviated,time:.shortened))").font(LingoTypography.supporting)
                                    if model.canReplay(selected) { OriginalAudioButton(word:selected) }
                                    Button(selected.starred ? "取消星标" : "星标") { model.star(selected) }.buttonStyle(LingoButtonStyle()).accessibilityLabel("\(selected.starred ? "取消星标" : "星标") \(selected.lemma)")
                                    Button("删除词条") { deleting=selected }.buttonStyle(LingoButtonStyle())
                                }.frame(maxWidth:.infinity,alignment:.leading) }
                            } else { StatePanel(title:"词条预览",detail:"选择一个词条，查看释义、原句与来源。") }
                        }
                    }.frame(width:LingoLayout.vocabPreviewWidth)
                }
            }
        }.padding(LingoSpacing.s8)
            .sheet(isPresented:$adding) { ManualWordSheet().environmentObject(model) }
            .confirmationDialog("删除这个词条？",isPresented:Binding(get:{deleting != nil},set:{if !$0 { deleting=nil }}),titleVisibility:.visible) {
                Button("删除词条",role:.destructive) { if let deleting { model.deleteWord(deleting) };deleting=nil }
                Button("取消",role:.cancel) { deleting=nil }
            } message: { Text("将移除生词和当前复习状态；历史学习统计保留。") }
            .task { model.refreshVocabulary() }
            .task(id:query) {
                do { try await Task.sleep(for:.milliseconds(200));guard !Task.isCancelled else { return }
                    let text=query.trimmingCharacters(in:.whitespacesAndNewlines)
                    searchLemma=(try? model.dictionary?.lookup(text))?.word ?? "";search=text
                } catch {}
            }
    }
}

private struct ManualWordSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var query=""
    @State private var definition: WordDefinition?
    @State private var message="输入英文单词或短语，从本地词典查询。"
    @State private var loading=false
    @FocusState private var focused: Bool
    private var existing: Bool { definition.map { definition in model.vocabulary.contains { $0.lemma == DictionaryService.normalize(definition.word) } } ?? false }
    var body: some View {
        VStack(alignment:.leading,spacing:LingoSpacing.s4) {
            HStack { Text("添加单词").font(LingoTypography.sectionTitle);Spacer();Button("关闭") { dismiss() }.keyboardShortcut(.cancelAction) }
            LingoSearchField(prompt:"英文单词或短语",text:$query).focused($focused)
            if let definition {
                HStack { Text(definition.word).font(LingoTypography.popoverWord);Text(definition.phonetic);Button { model.lookup.speak(text:definition.word) } label: { Label("发音",systemImage:"speaker.wave.2") }.buttonStyle(LingoButtonStyle()) }
                Text(definition.partOfSpeech).foregroundStyle(LingoColors.textSecondary)
                ScrollView { VStack(alignment:.leading,spacing:12) { Text(definition.chinese);Text(definition.english).foregroundStyle(LingoColors.textSecondary) }.frame(maxWidth:.infinity,alignment:.leading) }.frame(maxHeight:180)
            } else { Text(loading ? "正在查词…" : message).foregroundStyle(LingoColors.textSecondary) }
            Button(existing ? "已收录" : "加入生词本") { save() }.buttonStyle(LingoButtonStyle(primary:true)).disabled(definition == nil || existing || loading)
        }.padding(LingoSpacing.s6).frame(width:500).onAppear { focused=true }
            .task(id:query) {
                definition=nil;loading=true
                do { try await Task.sleep(for:.milliseconds(200));guard !Task.isCancelled else { return }
                    guard let dictionary=model.dictionary else { throw LingoError.message("词典不可用，请在设置中查看词典版本。") }
                    definition=try dictionary.lookup(query);message=query.isEmpty ? "输入英文单词或短语，从本地词典查询。" : "词典未收录这个词条，请检查拼写。"
                } catch is CancellationError { return }
                catch { message=error.localizedDescription }
                loading=false
            }
    }
    private func save() {
        guard let definition else { return }
        do {
            guard let store=model.store else { throw LingoError.message("本地数据库不可用。") }
            try store.saveVocabulary(VocabularyEntry(lemma:definition.word,displayForm:query,definition:definition,explanation:nil,sentenceEN:"",sentenceZH:"",mediaID:nil,cueID:nil,startMs:nil,endMs:nil))
            model.refreshVocabulary();model.selectedVocabularyID=try store.vocabulary(lemma:definition.word)?["id"];dismiss()
        } catch { message=error.localizedDescription;self.definition=nil }
    }
}

@MainActor func sourceTitle(_ word: VocabularyRecord,model: AppModel) -> String {
    guard let id=word.mediaID else { return "手动添加" }
    return model.mediaItems.first(where:{$0.id == id})?.title ?? "原媒体已移除"
}
struct WordIdentity: View {
    @EnvironmentObject var model: AppModel
    let word: VocabularyRecord
    let large: Bool
    var body: some View {
        VStack(alignment:large ? .center : .leading,spacing:LingoSpacing.s3) {
            Text(word.lemma).font(large ? LingoTypography.reviewWord : LingoTypography.popoverWord).textSelection(.enabled)
            Text([word.partOfSpeech,word.phonetic].filter{!$0.isEmpty}.joined(separator:" · ")).foregroundStyle(LingoColors.textSecondary)
            Button { model.lookup.speak(text:word.lemma) } label: { Label("美式发音",systemImage:"speaker.wave.2") }.buttonStyle(LingoButtonStyle()).accessibilityLabel("朗读 \(word.lemma)，美式发音")
        }.frame(maxWidth:.infinity,alignment:large ? .center : .leading)
    }
}
struct WordAnswer: View {
    let word: VocabularyRecord
    var body: some View {
        VStack(alignment:.leading,spacing:LingoSpacing.s3) {
            if !word.chinese.isEmpty { Text(word.chinese).textSelection(.enabled) }
            if !word.english.isEmpty { Text(word.english).foregroundStyle(LingoColors.textSecondary).textSelection(.enabled) }
            if word.chinese.isEmpty && word.english.isEmpty { Text("词典未收录").foregroundStyle(LingoColors.textSecondary) }
            if !word.explanation.isEmpty {
                Divider();Text("本句语境解释 · DeepSeek").font(LingoTypography.sectionTitle)
                Text(word.explanation).textSelection(.enabled)
            }
            if !word.sentenceEN.isEmpty {
                Divider();Text("原句").font(LingoTypography.sectionTitle)
                Text(word.sentenceEN).textSelection(.enabled)
                if !word.sentenceZH.isEmpty { Text(word.sentenceZH).foregroundStyle(LingoColors.textSecondary).textSelection(.enabled) }
            }
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
}
struct OriginalAudioButton: View {
    @EnvironmentObject var model: AppModel
    let word: VocabularyRecord
    var body: some View { Button { model.replay(word) } label: { Label("原声",systemImage:"play.fill") }.buttonStyle(LingoButtonStyle()).accessibilityLabel("播放 \(word.lemma) 所在原句，句末暂停") }
}
