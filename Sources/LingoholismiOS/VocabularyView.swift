import SwiftUI
import LingoCore

struct IOSVocabularyView: View {
    @EnvironmentObject private var model: IOSAppModel
    @Environment(\.lingoTheme) private var theme
    let review: () -> Void
    let replay: (VocabularyRecord) -> Void
    @State private var query=""
    @State private var search=""
    @State private var searchLemma=""
    @State private var filter="全部"
    @State private var source: String?
    @State private var adding=false
    @State private var deleting: VocabularyRecord?
    @StateObject private var speech=WordSpeech()
    private var rows: [VocabularyRecord] {
        model.vocabulary.filter { word in
            (filter != "待复习" || word.dueAt<=Date()) && (filter != "星标" || word.starred) &&
            (source == nil || (word.mediaID ?? "manual") == source) &&
            (search.isEmpty || word.lemma == searchLemma || [word.lemma,word.displayForm,word.chinese,word.english,model.sourceTitle(word)].contains { $0.localizedCaseInsensitiveContains(search) })
        }
    }
    private var sources: [String] { Array(Set(model.vocabulary.map { $0.mediaID ?? "manual" })).sorted() }
    var body: some View {
        ScrollView {
            LazyVStack(alignment:.leading,spacing:0) {
                LingoPageHeader("词汇本") { Button("添加单词",systemImage:"plus") { adding=true }.buttonStyle(LingoButtonStyle()).labelStyle(.titleAndIcon).font(.subheadline) }
                LingoSearchField(prompt:"搜索词条、词形、释义或来源",text:$query,identifier:"vocabulary.search").padding(.top,LingoSpacing.grid)
                ScrollView(.horizontal,showsIndicators:false) {
                    HStack(spacing:0) {
                        ForEach(["全部","待复习","星标"],id:\.self) { value in LingoTabButton(title:value,selected:filter == value) { filter=value } }
                        Menu {
                            Picker("按来源",selection:$source) {
                                Text("全部来源").tag(String?.none)
                                ForEach(sources,id:\.self) { id in Text(sourceTitle(id)).tag(Optional(id)) }
                            }
                        } label: { Label(source.map(sourceTitle) ?? "按来源",systemImage:"line.3.horizontal.decrease").font(.subheadline).lineLimit(1).foregroundStyle(source == nil ? theme.textSecondary : theme.brandText).padding(.horizontal,LingoSpacing.elementGap + 2).frame(minHeight:LingoControl.minimumHitArea).contentShape(Rectangle()) }.accessibilityIdentifier("vocabulary.sources")
                    }.padding(.horizontal,LingoSpacing.pageHorizontal - LingoSpacing.elementGap - 2)
                }.padding(.horizontal,-LingoSpacing.pageHorizontal).padding(.top,LingoSpacing.elementGap)
                Button(action:review) {
                    HStack(alignment:.firstTextBaseline) {
                        Text("今日复习").font(.subheadline).foregroundStyle(theme.textSecondary)
                        Text("\(model.due) 个词待复习").font(.headline)
                        Spacer()
                        Text("开始复习 →").font(.subheadline.weight(.medium))
                    }.foregroundStyle(theme.brandText).padding(.horizontal,LingoSpacing.cardGap).frame(maxWidth:.infinity,minHeight:LingoControl.buttonHeight + 8,alignment:.leading)
                        .background(theme.brandSoft,in:RoundedRectangle(cornerRadius:LingoRadius.block)).contentShape(Rectangle())
                }.buttonStyle(.plain).padding(.top,LingoSpacing.cardGap).accessibilityIdentifier("vocabulary.review")
                if let error=model.vocabularyError {
                    HStack { Text(error).font(.footnote).foregroundStyle(theme.danger);Spacer();Button("重试") { model.refreshVocabulary() }.buttonStyle(LingoButtonStyle()) }.padding(.top,LingoSpacing.elementGap)
                }
                if rows.isEmpty { EmptyState(title:model.vocabulary.isEmpty ? "还没有收藏的词汇" : "没有符合条件的词条",detail:model.vocabulary.isEmpty ? "点字幕收藏，或手动添加单词。" : "调整搜索、来源或筛选后再试。",symbol:"book") }
                ForEach(rows) { word in
                    HStack(alignment:.top,spacing:0) {
                        NavigationLink { IOSWordDetail(wordID:word.id,replay:replay) } label: {
                            VStack(alignment:.leading,spacing:LingoSpacing.grid) {
                                HStack(alignment:.firstTextBaseline,spacing:LingoSpacing.elementGap) {
                                    Text(word.lemma).font(.title3.bold()).foregroundStyle(theme.textPrimary)
                                    if !word.phonetic.isEmpty { Text(word.phonetic).font(.footnote).lineLimit(1).foregroundStyle(theme.textSecondary) }
                                }
                                Text(word.chinese.isEmpty ? "暂无中文释义" : word.chinese).font(.subheadline).lineLimit(2).multilineTextAlignment(.leading).foregroundStyle(theme.textPrimary)
                                Text(model.sourceTitle(word)).font(.caption).lineLimit(1).foregroundStyle(theme.textPlaceholder)
                            }.padding(.vertical,LingoSpacing.rowVertical).frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityIdentifier("vocabulary.word."+word.lemma)
                        HStack(spacing:0) {
                            Button { speech.speak(word.lemma) } label: { Image(systemName:"speaker.wave.2").frame(width:44,height:44).contentShape(Rectangle()) }.foregroundStyle(theme.textSecondary).accessibilityLabel("朗读 "+word.lemma)
                            Button { model.star(word) } label: { Image(systemName:word.starred ? "star.fill" : "star").frame(width:44,height:44).contentShape(Rectangle()) }.foregroundStyle(word.starred ? theme.star : theme.textSecondary).accessibilityLabel((word.starred ? "取消星标 " : "星标 ")+word.lemma)
                        }.buttonStyle(.plain).padding(.trailing,-LingoSpacing.cardGap).padding(.top,LingoSpacing.grid)
                    }.overlay(alignment:.bottom) { LingoHairline() }.contextMenu {
                        Button("复制单词") { UIPasteboard.general.string=word.lemma }
                        Button("查看原句") { replay(word) }.disabled(!model.canReplay(word))
                        Button("删除词条",role:.destructive) { deleting=word }
                    }
                }
            }.padding(.horizontal,LingoSpacing.pageHorizontal).padding(.bottom,LingoSpacing.sectionVertical)
        }.background(theme.surface).scrollDismissesKeyboard(.interactively)
            .sheet(isPresented:$adding) { IOSManualWordSheet().presentationCornerRadius(LingoRadius.sheet) }
            .confirmationDialog("删除这个词条？",isPresented:Binding(get:{deleting != nil},set:{if !$0 { deleting=nil }}),titleVisibility:.visible) {
                Button("删除词条",role:.destructive) { if let deleting { _=model.deleteWord(deleting) };deleting=nil }
            } message: { Text("将移除生词和当前复习状态；历史学习统计保留。") }
            .task { model.refreshVocabulary() }
            .task(id:query) {
                do { try await Task.sleep(for:.milliseconds(200));try Task.checkCancellation()
                    let text=query.trimmingCharacters(in:.whitespacesAndNewlines)
                    let lemma=(try? await model.dictionary?.lookup(text))?.word ?? ""
                    try Task.checkCancellation();searchLemma=lemma;search=text
                } catch {}
            }
    }
    private func sourceTitle(_ id: String) -> String { id == "manual" ? "手动添加" : model.items.first { $0.id == id }?.title ?? "原媒体已移除" }
}

struct IOSWordDetail: View {
    @EnvironmentObject private var model: IOSAppModel
    @Environment(\.lingoTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    let wordID: String
    let replay: (VocabularyRecord) -> Void
    @State private var deleting=false
    @State private var explanation=""
    @State private var message=""
    @State private var explaining=false
    private var word: VocabularyRecord? { model.vocabulary.first { $0.id == wordID } }
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:LingoSpacing.sectionVertical) {
                if let word {
                    IOSWordIdentity(word:word)
                    LingoHairline()
                    VStack(alignment:.leading,spacing:LingoSpacing.elementGap) {
                        Text("来源 · "+model.sourceTitle(word)).font(.subheadline.weight(.semibold))
                        if let start=word.startMs { Text(playerTime(Double(start)/1000)).font(.caption.monospacedDigit()).foregroundStyle(theme.textSecondary) }
                        if model.canReplay(word) { Button("原句回放",systemImage:"play.fill") { replay(word) }.buttonStyle(LingoButtonStyle(primary:true)) }
                        else { Text(word.mediaID == nil ? "此词条为手动添加，无来源媒体。" : "原媒体已移除或时间区间不完整，无法回放。").font(.subheadline).foregroundStyle(theme.textSecondary) }
                        Text("下次复习 · "+word.dueAt.formatted(date:.abbreviated,time:.shortened)).font(.footnote).foregroundStyle(theme.textSecondary)
                    }
                    LingoHairline()
                    IOSWordAnswer(word:word)
                    LingoHairline()
                    VStack(alignment:.leading,spacing:LingoSpacing.elementGap) {
                        Text("AI 语境解释").font(.subheadline.weight(.semibold))
                        if !word.explanation.isEmpty { Text(word.explanation) }
                        else if !explanation.isEmpty { Text(explanation) }
                        else if word.sentenceEN.isEmpty { Text("手动添加的词条没有来源原句。").foregroundStyle(theme.textSecondary) }
                        if !word.sentenceEN.isEmpty {
                            Button(explaining ? "正在解释…" : "获取 AI 语境解释",systemImage:"sparkles") {
                                explaining=true;message=""
                                Task { defer { explaining=false };do { explanation=try await model.explain(word) } catch { message=error.localizedDescription } }
                            }.buttonStyle(LingoButtonStyle()).disabled(explaining)
                        }
                        if !message.isEmpty { Text(message).font(.subheadline).foregroundStyle(theme.textSecondary) }
                    }
                    LingoHairline()
                    HStack {
                        Button(word.starred ? "取消星标" : "星标") { model.star(word) }.buttonStyle(LingoButtonStyle())
                        Spacer()
                        Button("删除词条",role:.destructive) { deleting=true }.buttonStyle(LingoButtonStyle(destructive:true))
                    }
                    if let error=model.vocabularyError { Text(error).foregroundStyle(theme.danger) }
                } else { EmptyState(title:"词条已移除",detail:"返回词汇本查看其他词条。",symbol:"book") }
            }.padding(.horizontal,LingoSpacing.pageHorizontal).padding(.vertical,LingoSpacing.cardGap)
        }.background(theme.surface).navigationTitle("词条详情").navigationBarTitleDisplayMode(.inline)
            .confirmationDialog("删除这个词条？",isPresented:$deleting,titleVisibility:.visible) {
                Button("删除词条",role:.destructive) { if let word,model.deleteWord(word) { dismiss() } }
            } message: { Text("将移除生词和当前复习状态；历史学习统计保留。") }
    }
}

struct IOSWordIdentity: View {
    @Environment(\.lingoTheme) private var theme
    let word: VocabularyRecord
    @StateObject private var speech=WordSpeech()
    var body: some View {
        VStack(alignment:.leading,spacing:LingoSpacing.grid) {
            HStack { Text(word.lemma).font(.largeTitle.bold());Spacer();Button { speech.speak(word.lemma) } label: { Image(systemName:"speaker.wave.2").frame(width:44,height:44).contentShape(Rectangle()) }.buttonStyle(.plain).foregroundStyle(theme.brandText).accessibilityLabel("朗读 "+word.lemma) }
            Text([word.partOfSpeech,word.phonetic].filter{!$0.isEmpty}.joined(separator:" · ")).font(.subheadline).foregroundStyle(theme.textSecondary)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
}
struct IOSWordAnswer: View {
    @Environment(\.lingoTheme) private var theme
    let word: VocabularyRecord
    var body: some View {
        VStack(alignment:.leading,spacing:LingoSpacing.cardGap) {
            if !word.chinese.isEmpty { Text(word.chinese) }
            if !word.english.isEmpty { Text(word.english).foregroundStyle(theme.textSecondary) }
            if word.chinese.isEmpty && word.english.isEmpty { Text("词典未收录").foregroundStyle(theme.textSecondary) }
            if !word.sentenceEN.isEmpty {
                LingoHairline();Text("来源原句").font(.subheadline.weight(.semibold));Text(word.sentenceEN)
                if !word.sentenceZH.isEmpty { Text(word.sentenceZH).foregroundStyle(theme.textSecondary) }
            }
        }.frame(maxWidth:.infinity,alignment:.leading).textSelection(.enabled)
    }
}
