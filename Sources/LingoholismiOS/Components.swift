import SwiftUI
import LingoCore

struct LingoCard: ViewModifier {
    @Environment(\.lingoTheme) private var theme
    func body(content: Content) -> some View {
        content.padding(LingoSpacing.cardPadding).frame(maxWidth:.infinity,alignment:.leading)
            .background(theme.surface,in:RoundedRectangle(cornerRadius:LingoRadius.card))
            .overlay(RoundedRectangle(cornerRadius:LingoRadius.card).stroke(theme.border,lineWidth:1))
    }
}
extension View { func lingoCard() -> some View { modifier(LingoCard()) } }
struct LingoButtonStyle: ButtonStyle {
    @Environment(\.lingoTheme) private var theme
    var primary=false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.body.weight(.semibold))
            .padding(.horizontal,LingoSpacing.cardPadding)
            .frame(minWidth:LingoControl.minimumHitArea,minHeight:LingoControl.buttonHeight)
            .foregroundStyle(primary ? theme.surface : theme.brandText)
            .background(primary ? theme.brandSolid : theme.brandSoft,in:RoundedRectangle(cornerRadius:LingoRadius.primaryButton))
            .contentShape(RoundedRectangle(cornerRadius:LingoRadius.primaryButton))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}
struct EmptyState: View {
    @Environment(\.lingoTheme) private var theme
    let title: String
    let detail: String
    var symbol="books.vertical"
    var body: some View {
        VStack(alignment:.leading,spacing:LingoSpacing.cardGap) {
            Image(systemName:symbol).font(.largeTitle).foregroundStyle(theme.brandText).accessibilityHidden(true)
            Text(title).font(.headline)
            Text(detail).font(.subheadline).foregroundStyle(theme.textSecondary).fixedSize(horizontal:false,vertical:true)
        }.lingoCard()
    }
}
struct MediaArtwork: View {
    @Environment(\.lingoTheme) private var theme
    let item: ContentItem
    var body: some View {
        Rectangle().fill(theme.brandSoft).overlay {
            if let path=item.coverPath,let image=UIImage(contentsOfFile:path) { Image(uiImage:image).resizable().scaledToFill() }
            else { Image(systemName:item.kind == .audio ? "headphones" : "play.rectangle").font(.largeTitle).foregroundStyle(theme.brandText) }
        }.clipped().accessibilityHidden(true)
    }
}
struct MediaTag: View {
    @Environment(\.lingoTheme) private var theme
    enum Tone { case brand,neutral,audio,warning }
    let text: String
    var tone: Tone = .neutral
    var body: some View {
        Text(text).font(.caption).padding(.horizontal,LingoSpacing.elementGap).padding(.vertical,LingoSpacing.grid)
            .foregroundStyle(tone == .brand ? theme.brandText : tone == .neutral ? theme.textSecondary : theme.textPrimary)
            .background(tone == .brand ? theme.brandSoft : tone == .audio ? theme.audioFill : tone == .warning ? theme.warningFill : theme.canvas,in:Capsule())
    }
}
struct ContentMetadata: View {
    let item: ContentItem
    var body: some View {
        ViewThatFits(in:.horizontal) {
            HStack { tags }
            VStack(alignment:.leading,spacing:LingoSpacing.elementGap) { tags }
        }
    }
    @ViewBuilder private var tags: some View {
        HStack {
            MediaTag(text:item.source == .r2 ? "R2" : "本地",tone:item.source == .r2 ? .brand : .neutral)
            MediaTag(text:item.kind == .video ? "视频" : "音频",tone:item.kind == .video ? .brand : .audio)
        }
        HStack {
            MediaTag(text:item.category ?? "未分类")
            if let difficulty=item.difficulty { MediaTag(text:difficulty) }
        }
    }
}
struct ContentRow: View {
    @EnvironmentObject private var model: IOSAppModel
    @Environment(\.lingoTheme) private var theme
    let item: ContentItem
    let open: () -> Void
    @State private var deleting=false
    @State private var editing=false
    var body: some View {
        VStack(alignment:.leading,spacing:LingoSpacing.cardGap) {
            Button(action:open) {
                VStack(alignment:.leading,spacing:LingoSpacing.cardGap) {
                    HStack(alignment:.top,spacing:LingoSpacing.cardGap) {
                        MediaArtwork(item:item).frame(width:88,height:88).clipShape(RoundedRectangle(cornerRadius:LingoRadius.thumbnail))
                        VStack(alignment:.leading,spacing:LingoSpacing.elementGap) {
                            Text(item.title).font(.headline).lineLimit(3).foregroundStyle(theme.textPrimary)
                            Text(item.durationMs.map { "\($0/60000) 分钟" } ?? "时长未知").font(.caption).foregroundStyle(theme.textSecondary)
                            ContentMetadata(item:item)
                        }.frame(maxWidth:.infinity,alignment:.leading)
                    }
                    if item.lastPlayed != nil,let progress=item.progress {
                        ProgressView(value:progress).tint(theme.brand)
                        Text("已学习 \(Int(progress*100))% · 剩余 \((item.remainingMs ?? 0)/60000) 分钟").font(.caption).foregroundStyle(theme.textSecondary)
                    }
                    if item.englishKey == nil || item.chineseKey == nil || item.missing {
                        VStack(alignment:.leading,spacing:LingoSpacing.grid) {
                            if item.englishKey == nil { MediaTag(text:"缺英文字幕",tone:.warning) }
                            if item.chineseKey == nil { MediaTag(text:"缺中文字幕",tone:.warning) }
                            if item.missing { MediaTag(text:"文件缺失",tone:.warning) }
                        }
                    }
                }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityHint("打开内容详情")
            if item.source == .local {
                HStack {
                    Button("编辑") { editing=true }.buttonStyle(LingoButtonStyle())
                    Spacer()
                    Button("删除",role:.destructive) { deleting=true }.buttonStyle(LingoButtonStyle())
                }
            }
        }.padding(LingoSpacing.cardPadding).frame(maxWidth:.infinity,alignment:.leading)
            .background {
                Button(action:open) {
                    RoundedRectangle(cornerRadius:LingoRadius.card).fill(theme.surface)
                        .contentShape(RoundedRectangle(cornerRadius:LingoRadius.card))
                }.buttonStyle(.plain).accessibilityHidden(true)
            }
            .overlay(RoundedRectangle(cornerRadius:LingoRadius.card).stroke(theme.border,lineWidth:1).allowsHitTesting(false))
            .confirmationDialog("删除此导入内容及 App 内媒体、字幕和封面？原文件保留。",isPresented:$deleting,titleVisibility:.visible) {
                Button("删除沙盒文件及记录",role:.destructive) { model.remove(item) }
                Button("取消",role:.cancel) {}
            }
            .sheet(isPresented:$editing) { ContentEditor(item:item).presentationCornerRadius(LingoRadius.sheet) }
    }
}
struct ContentEditor: View {
    @EnvironmentObject private var model: IOSAppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.lingoTheme) private var theme
    let item: ContentItem
    @State private var difficulty=""
    @State private var category=""
    var body: some View {
        NavigationStack {
            Form {
                Section(item.title) {
                    Picker("难度",selection:$difficulty) { ForEach(["","初级","中级","高级"],id:\.self) { Text($0.isEmpty ? "未设置" : $0).tag($0) } }
                    TextField("分类（可留空）",text:$category)
                }.listRowBackground(theme.surface)
                if let error=model.errorMessage { Text(error).foregroundStyle(theme.danger).listRowBackground(theme.surface) }
            }.scrollContentBackground(.hidden).background(theme.canvas).foregroundStyle(theme.textPrimary)
                .navigationTitle("编辑本地内容").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement:.cancellationAction) { Button("取消") { dismiss() }.frame(minHeight:LingoControl.minimumHitArea) }
                    ToolbarItem(placement:.confirmationAction) { Button("保存") { if model.edit(item,difficulty:difficulty,category:category) { dismiss() } }.frame(minHeight:LingoControl.minimumHitArea) }
                }
        }.onAppear { difficulty=item.difficulty ?? "";category=item.category ?? "" }
    }
}
