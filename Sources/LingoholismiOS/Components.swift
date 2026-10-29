import SwiftUI
import LingoCore

// MARK: - Flat primitives (2026-10-24 flat UI)
// No borders, no shadows. Structure comes from white space and 0.5pt hairlines.

/// Very light tonal block with a small radius. Use only where a block is genuinely needed.
struct LingoCard: ViewModifier {
    @Environment(\.lingoTheme) private var theme
    func body(content: Content) -> some View {
        content.padding(LingoSpacing.cardPadding).frame(maxWidth:.infinity,alignment:.leading)
            .background(theme.canvas,in:RoundedRectangle(cornerRadius:LingoRadius.block))
    }
}
extension View { func lingoCard() -> some View { modifier(LingoCard()) } }

struct LingoHairline: View {
    @Environment(\.lingoTheme) private var theme
    var body: some View {
        Rectangle().fill(theme.textPlaceholder.opacity(0.3)).frame(height:LingoControl.hairline).accessibilityHidden(true)
    }
}

/// Primary: solid flat rectangle, 44pt, radius 8. Secondary: text only, no background. Both keep the whole frame tappable.
struct LingoButtonStyle: ButtonStyle {
    @Environment(\.lingoTheme) private var theme
    @Environment(\.isEnabled) private var enabled
    var primary=false
    var destructive=false
    var fill=false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.body.weight(.medium))
            .padding(.horizontal,primary ? LingoSpacing.pageHorizontal : LingoSpacing.elementGap)
            .frame(maxWidth:fill ? .infinity : nil)
            .frame(minWidth:LingoControl.minimumHitArea,minHeight:LingoControl.buttonHeight)
            .foregroundStyle(primary ? theme.surface : destructive ? theme.danger : theme.brandText)
            .background(primary ? theme.brandSolid : theme.transparent,in:RoundedRectangle(cornerRadius:LingoRadius.primaryButton))
            .contentShape(Rectangle())
            .opacity(!enabled ? 0.4 : configuration.isPressed ? 0.6 : 1)
    }
}
/// Quiet tonal block (very light fill) for grouped choices such as review grades.
struct LingoTonalButtonStyle: ButtonStyle {
    @Environment(\.lingoTheme) private var theme
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.body.weight(.medium))
            .frame(maxWidth:.infinity,minHeight:LingoControl.minimumHitArea + 12)
            .foregroundStyle(theme.textPrimary)
            .background(theme.canvas,in:RoundedRectangle(cornerRadius:LingoRadius.block))
            .contentShape(Rectangle())
            .opacity(!enabled ? 0.4 : configuration.isPressed ? 0.6 : 1)
    }
}
/// Full-width left-aligned text row (settings lists).
struct LingoRowButtonStyle: ButtonStyle {
    @Environment(\.lingoTheme) private var theme
    @Environment(\.isEnabled) private var enabled
    var destructive=false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.body)
            .frame(maxWidth:.infinity,minHeight:LingoControl.minimumHitArea,alignment:.leading)
            .foregroundStyle(destructive ? theme.danger : theme.brandText)
            .contentShape(Rectangle())
            .opacity(!enabled ? 0.4 : configuration.isPressed ? 0.6 : 1)
    }
}
struct LingoThinProgressStyle: ProgressViewStyle {
    @Environment(\.lingoTheme) private var theme
    func makeBody(configuration: Configuration) -> some View {
        let fraction=min(1,max(0,configuration.fractionCompleted ?? 0))
        return GeometryReader { geometry in
            ZStack(alignment:.leading) {
                Rectangle().fill(theme.textPlaceholder.opacity(0.25))
                Rectangle().fill(theme.brand).frame(width:geometry.size.width*fraction)
            }
        }.frame(height:2).accessibilityElement(children:.ignore).accessibilityValue(Text("\(Int(fraction*100))%"))
    }
}

/// Flat light-grey field. The whole background is the tap/focus area.
struct LingoSearchField: View {
    @Environment(\.lingoTheme) private var theme
    let prompt: String
    @Binding var text: String
    var icon: String? = "magnifyingglass"
    var identifier="lingo.field"
    var submit: SubmitLabel = .search
    @FocusState private var focused: Bool
    var body: some View {
        HStack(spacing:LingoSpacing.elementGap) {
            if let icon { Image(systemName:icon).font(.system(size:15)).foregroundStyle(theme.textPlaceholder).accessibilityHidden(true) }
            TextField(prompt,text:$text).focused($focused).textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(submit).accessibilityIdentifier(identifier)
            if !text.isEmpty {
                Button { text="" } label: { Image(systemName:"xmark.circle.fill").frame(width:LingoControl.minimumHitArea,height:LingoControl.minimumHitArea).contentShape(Rectangle()) }
                    .buttonStyle(.plain).foregroundStyle(theme.textPlaceholder).accessibilityLabel("清除").padding(.trailing,-LingoSpacing.elementGap)
            }
        }.padding(.horizontal,LingoSpacing.cardGap).frame(minHeight:LingoControl.searchFieldHeight)
            .background(theme.canvas,in:RoundedRectangle(cornerRadius:LingoRadius.field))
            .contentShape(Rectangle()).onTapGesture { focused=true }
    }
}

/// Text tab: selected = brand colour + semibold + 2pt underline. No capsule.
struct LingoTabButton: View {
    @Environment(\.lingoTheme) private var theme
    let title: String
    let selected: Bool
    let action: () -> Void
    var body: some View {
        Button(action:action) {
            Text(title).font(.subheadline.weight(selected ? .semibold : .regular)).lineLimit(1)
                .foregroundStyle(selected ? theme.brandText : theme.textSecondary)
                .padding(.horizontal,LingoSpacing.elementGap + 2).frame(minWidth:LingoControl.minimumHitArea,minHeight:LingoControl.minimumHitArea)
                .overlay(alignment:.bottom) { Rectangle().fill(selected ? theme.brandText : theme.transparent).frame(height:2).padding(.horizontal,LingoSpacing.elementGap + 2) }
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct LingoSectionTitle: View {
    let title: String
    init(_ title: String) { self.title=title }
    var body: some View {
        Text(title).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
            .padding(.top,LingoSpacing.sectionVertical).padding(.bottom,LingoSpacing.grid)
    }
}

/// In-page title (the system navigation bar is hidden on tab roots) with the settings entry on the right.
struct LingoPageHeader<Trailing: View>: View {
    @Environment(\.lingoTheme) private var theme
    let title: String
    let trailing: Trailing
    init(_ title: String,@ViewBuilder trailing: () -> Trailing) { self.title=title;self.trailing=trailing() }
    var body: some View {
        HStack(spacing:0) {
            Text(title).font(.system(size:28,weight:.bold)).lineLimit(1).minimumScaleFactor(0.8).accessibilityAddTraits(.isHeader)
            Spacer(minLength:LingoSpacing.elementGap)
            trailing.dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            NavigationLink { IOSSettingsView() } label: {
                Image(systemName:"gearshape").font(.system(size:20)).frame(width:LingoControl.minimumHitArea,height:LingoControl.minimumHitArea).contentShape(Rectangle())
            }.buttonStyle(.plain).foregroundStyle(theme.textSecondary).accessibilityLabel("设置").padding(.trailing,-LingoSpacing.cardGap)
        }.frame(minHeight:LingoControl.minimumHitArea)
    }
}
extension LingoPageHeader where Trailing == EmptyView {
    init(_ title: String) { self.init(title) { EmptyView() } }
}

struct EmptyState: View {
    @Environment(\.lingoTheme) private var theme
    let title: String
    let detail: String
    var symbol="books.vertical"
    var body: some View {
        VStack(alignment:.leading,spacing:LingoSpacing.elementGap) {
            Image(systemName:symbol).font(.title2).foregroundStyle(theme.textPlaceholder).accessibilityHidden(true)
            Text(title).font(.headline)
            Text(detail).font(.subheadline).foregroundStyle(theme.textSecondary).fixedSize(horizontal:false,vertical:true)
        }.padding(.vertical,LingoSpacing.sectionVertical).frame(maxWidth:.infinity,alignment:.leading)
    }
}
struct MediaArtwork: View {
    @Environment(\.lingoTheme) private var theme
    let item: ContentItem
    var body: some View {
        Rectangle().fill(theme.brandSoft).overlay {
            if let path=item.coverPath,let image=UIImage(contentsOfFile:path) { Image(uiImage:image).resizable().scaledToFill() }
            else { Image(systemName:item.kind == .audio ? "headphones" : "play.rectangle").font(.title2).foregroundStyle(theme.brandText) }
        }.clipped().accessibilityHidden(true)
    }
}

// MARK: - Content rows
struct ContentRow: View {
    @EnvironmentObject private var model: IOSAppModel
    @Environment(\.lingoTheme) private var theme
    let item: ContentItem
    let open: () -> Void
    @State private var deleting=false
    @State private var editing=false
    /// One plain-text line: source · type · category · difficulty.
    private var meta: String {
        [item.source == .r2 ? "R2" : "本地",item.kind == .video ? "视频" : "音频",item.category,item.difficulty].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator:" · ")
    }
    private var timing: String {
        var parts=[item.durationMs.map { "\($0/60000) 分钟" } ?? "时长未知"]
        if item.lastPlayed != nil,let progress=item.progress { parts.append("已学习 \(Int(progress*100))%") }
        return parts.joined(separator:" · ")
    }
    private var warning: String {
        var parts: [String]=[]
        if item.englishKey == nil { parts.append("缺英文字幕") }
        if item.chineseKey == nil { parts.append("缺中文字幕") }
        if item.missing { parts.append("文件缺失") }
        return parts.joined(separator:" · ")
    }
    var body: some View {
        HStack(alignment:.top,spacing:0) {
            Button(action:open) {
                HStack(alignment:.top,spacing:LingoSpacing.cardGap) {
                    MediaArtwork(item:item).frame(width:LingoControl.thumbnail,height:LingoControl.thumbnail).clipShape(RoundedRectangle(cornerRadius:LingoRadius.thumb))
                    VStack(alignment:.leading,spacing:LingoSpacing.grid) {
                        Text(item.title).font(.body.weight(.medium)).lineLimit(2).multilineTextAlignment(.leading).foregroundStyle(theme.textPrimary)
                        Text(meta).font(.caption).lineLimit(1).foregroundStyle(theme.textSecondary)
                        Text(timing).font(.caption).lineLimit(1).foregroundStyle(theme.textSecondary)
                        if item.lastPlayed != nil,let progress=item.progress {
                            ProgressView(value:progress).progressViewStyle(LingoThinProgressStyle()).padding(.top,2)
                        }
                        if !warning.isEmpty { Text(warning).font(.caption).lineLimit(1).foregroundStyle(theme.warning) }
                    }.frame(maxWidth:.infinity,alignment:.leading)
                }.padding(.vertical,LingoSpacing.rowVertical).frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityHint("打开内容详情")
            if item.source == .local {
                Menu {
                    Button("编辑") { editing=true }
                    Button("删除",role:.destructive) { deleting=true }
                } label: {
                    Image(systemName:"ellipsis").font(.system(size:16)).foregroundStyle(theme.textSecondary)
                        .frame(width:LingoControl.minimumHitArea,height:LingoControl.minimumHitArea).contentShape(Rectangle())
                }.accessibilityLabel("更多操作").padding(.trailing,-LingoSpacing.cardGap)
            }
        }.frame(maxWidth:.infinity,alignment:.leading)
            .overlay(alignment:.bottom) { LingoHairline() }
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
            }.scrollContentBackground(.hidden).background(theme.surface).foregroundStyle(theme.textPrimary)
                .navigationTitle("编辑本地内容").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement:.cancellationAction) { Button("取消") { dismiss() }.frame(minHeight:LingoControl.minimumHitArea) }
                    ToolbarItem(placement:.confirmationAction) { Button("保存") { if model.edit(item,difficulty:difficulty,category:category) { dismiss() } }.frame(minHeight:LingoControl.minimumHitArea) }
                }
        }.onAppear { difficulty=item.difficulty ?? "";category=item.category ?? "" }
    }
}

/// Flat, opaque system chrome. Liquid Glass is disabled in Info.plist
/// (UIDesignRequiresCompatibility); these appearances give the tab bar and the
/// navigation bar a solid surface, a 0.5pt border-colour hairline and no shadow.
/// The player hides both bars itself, so its black/transparent rules are unaffected.
enum LingoChrome {
    static func install() {
        let palette=LingoPalette.light
        let hairline=UIColor(palette.border)
        let tab=UITabBarAppearance()
        tab.configureWithOpaqueBackground()
        tab.backgroundColor=UIColor(palette.surface)
        tab.backgroundEffect=nil
        tab.shadowColor=hairline
        for item in [tab.stackedLayoutAppearance,tab.inlineLayoutAppearance,tab.compactInlineLayoutAppearance] {
            item.normal.iconColor=UIColor(palette.textSecondary)
            item.normal.titleTextAttributes=[.foregroundColor:UIColor(palette.textSecondary)]
            item.selected.iconColor=UIColor(palette.brandText)
            item.selected.titleTextAttributes=[.foregroundColor:UIColor(palette.brandText)]
        }
        UITabBar.appearance().standardAppearance=tab
        UITabBar.appearance().scrollEdgeAppearance=tab
        UITabBar.appearance().tintColor=UIColor(palette.brandText)
        UITabBar.appearance().unselectedItemTintColor=UIColor(palette.textSecondary)
        let bar=UINavigationBarAppearance()
        bar.configureWithOpaqueBackground()
        bar.backgroundColor=UIColor(palette.surface)
        bar.backgroundEffect=nil
        bar.shadowColor=hairline
        bar.titleTextAttributes=[.foregroundColor:UIColor(palette.textPrimary)]
        bar.largeTitleTextAttributes=[.foregroundColor:UIColor(palette.textPrimary)]
        UINavigationBar.appearance().standardAppearance=bar
        UINavigationBar.appearance().scrollEdgeAppearance=bar
        UINavigationBar.appearance().compactAppearance=bar
        UINavigationBar.appearance().compactScrollEdgeAppearance=bar
        UINavigationBar.appearance().tintColor=UIColor(palette.brandText)
    }
}
