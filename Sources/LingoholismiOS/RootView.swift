import SwiftUI
import LingoCore
import UniformTypeIdentifiers

enum IOSTab: String,CaseIterable {
    case home,library,learn,vocabulary,review
    var title: String { switch self { case .home:"Home";case .library:"Library";case .learn:"Learn";case .vocabulary:"Vocabulary";case .review:"Review" } }
    var symbol: String { switch self { case .home:"house";case .library:"books.vertical";case .learn:"play.circle";case .vocabulary:"book";case .review:"checkmark.square" } }
}
struct IOSRootView: View {
    @EnvironmentObject private var model: IOSAppModel
    @Environment(\.lingoTheme) private var theme
    @State private var tab: IOSTab = .home
    @State private var playerOrigin: IOSTab = .library
    init() { LingoChrome.install() }
    var body: some View {
        TabView(selection:$tab) {
            ForEach(IOSTab.allCases,id:\.self) { destination in
                NavigationStack {
                    Group {
                        if model.repository == nil {
                            EmptyState(title:"无法打开用户数据库",detail:model.errorMessage ?? "请重新启动 App。",symbol:"exclamationmark.triangle")
                                .padding(LingoSpacing.pageHorizontal)
                        } else {
                        switch destination {
                        case .home: HomeView(open:open)
                        case .library: LibraryView(open:open)
                        case .learn: IOSLearnView(open:open,onBack:{ tab = playerOrigin })
                        case .vocabulary: IOSVocabularyView(review:{ tab = .review },replay:replay)
                        case .review: IOSReviewView(session:model.review,vocabulary:{ tab = .vocabulary },learn:{ tab = .library },replay:replay)
                        }
                        }
                    }.frame(maxWidth:.infinity,maxHeight:.infinity).background(theme.canvas).foregroundStyle(theme.textPrimary)
                        .toolbar(.hidden,for:.navigationBar)
                }.tabItem { Label(destination.title,systemImage:destination.symbol) }.badge(destination == .review ? model.due : 0).tag(destination)
            }
        }.onChange(of:tab) { old,new in
            if new == .learn && old != .learn { playerOrigin=old }
            if old == .learn && new != .learn { model.leavePlayer() }
        }
            .overlay(alignment:.top) { if model.syncing { HStack { ProgressView().controlSize(.small).tint(theme.brandText);Text("正在同步学习数据…") }.font(.footnote).foregroundStyle(theme.textSecondary).padding(LingoSpacing.elementGap).background(theme.surface).clipShape(RoundedRectangle(cornerRadius:LingoRadius.card)).allowsHitTesting(false) } }
            .overlay(alignment:.bottom) { if let notice=model.syncNotice { Text(notice).font(.footnote).foregroundStyle(theme.textPrimary).padding(LingoSpacing.elementGap).background(theme.surface).clipShape(RoundedRectangle(cornerRadius:LingoRadius.card)).padding(.bottom,LingoSpacing.pageHorizontal).allowsHitTesting(false) } }
            .onReceive(Timer.publish(every:30,on:.main,in:.common).autoconnect()) { _ in model.refreshVocabulary() }
            .tint(theme.brandText)
            .toolbarBackground(theme.surface,for:.tabBar)
            .toolbarBackground(.visible,for:.tabBar)
    }
    private func open(_ item: ContentItem) { model.open(item);tab = .learn }
    private func replay(_ word: VocabularyRecord) { Task { if await model.replay(word) { tab = .learn } } }
}
/// Observe selection inside the cached tab, so a new item invalidates the player page itself.
struct IOSLearnView: View {
    @EnvironmentObject private var model: IOSAppModel
    let open: (ContentItem) -> Void
    let onBack: () -> Void
    var body: some View {
        if let item=model.selectedContent ?? model.recent {
            IOSPlayerPage(item:item,onBack:onBack).id(item.id)
        } else { LibraryView(open:open) }
    }
}
/// Sync status as one or two quiet secondary lines plus a text-only refresh button.
struct LibraryStatus: View {
    @EnvironmentObject private var model: IOSAppModel
    @Environment(\.lingoTheme) private var theme
    private var line: String {
        if model.loading { return "正在同步…" }
        if model.endpoint.isEmpty { return "在设置中连接 R2" }
        guard let date=model.fetchedAt else { return "R2 资料库" }
        return "R2 资料库 · 同步于 \(date.formatted(date:.abbreviated,time:.shortened))"
    }
    var body: some View {
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:LingoSpacing.elementGap) {
                if model.loading { ProgressView().controlSize(.small).tint(theme.brandText) }
                Text(line).lineLimit(1).foregroundStyle(theme.textSecondary)
                Spacer(minLength:0)
                Button("刷新") { Task { await model.refresh() } }.buttonStyle(LingoButtonStyle()).font(.footnote).disabled(model.loading || model.endpoint.isEmpty)
            }
            if model.stale { Text("缓存索引 · 数据可能过期").foregroundStyle(theme.warning) }
            if let message=model.contentMessage { Text(message).foregroundStyle(theme.textSecondary).textSelection(.enabled) }
            if let error=model.errorMessage { Text(error).foregroundStyle(theme.danger).textSelection(.enabled) }
        }.font(.footnote)
    }
}
struct ContentFilters: View {
    @Binding var filter: String
    var body: some View {
        ScrollView(.horizontal,showsIndicators:false) {
            HStack(spacing:0) {
                ForEach(["全部","视频","播客","继续学习","初级","中级","高级"],id:\.self) { value in
                    LingoTabButton(title:value,selected:filter == value) { filter=value }
                }
            }.padding(.horizontal,LingoSpacing.pageHorizontal - LingoSpacing.elementGap - 2)
        }.padding(.horizontal,-LingoSpacing.pageHorizontal)
    }
}
struct LibraryView: View {
    @EnvironmentObject private var model: IOSAppModel
    @Environment(\.lingoTheme) private var theme
    let open: (ContentItem) -> Void
    @State private var search=""
    @State private var filter="全部"
    @State private var choosing=false
    private var filtered: [ContentItem] { model.items.filter { $0.matches(filter) && (search.isEmpty || $0.title.localizedCaseInsensitiveContains(search)) } }
    var body: some View {
        ScrollView {
            LazyVStack(alignment:.leading,spacing:0) {
                LingoPageHeader("资料库")
                HStack(spacing:LingoSpacing.elementGap) {
                    LingoSearchField(prompt:"搜索资料库",text:$search)
                    Button { choosing=true } label: { Text(model.importing ? "复制中…" : "导入") }
                        .buttonStyle(LingoButtonStyle(primary:true)).disabled(model.importing).accessibilityLabel(model.importing ? "正在复制到 App" : "导入本地媒体")
                }.padding(.top,LingoSpacing.grid)
                LibraryStatus().padding(.top,LingoSpacing.cardGap)
                ContentFilters(filter:$filter).padding(.top,LingoSpacing.elementGap)
                if filtered.isEmpty { EmptyState(title:model.items.isEmpty ? "资料库为空" : "没有匹配的内容",detail:model.items.isEmpty ? "连接你的 R2 资料库，或从文件 App 导入视频与音频。" : "尝试其他关键词或筛选。") }
                ForEach(filtered) { item in ContentRow(item:item) { open(item) } }
                Text("导入时可同时选择同名 .en.srt / .zh.srt 与封面；普通 .srt 不自动指定语言。").font(.caption).foregroundStyle(theme.textSecondary).padding(.top,LingoSpacing.sectionVertical)
            }.padding(.horizontal,LingoSpacing.pageHorizontal).padding(.bottom,LingoSpacing.sectionVertical)
        }.background(theme.surface).scrollDismissesKeyboard(.interactively)
            .refreshable { await model.refresh() }
            .fileImporter(isPresented:$choosing,allowedContentTypes:[.movie,.audio,.image,UTType(filenameExtension:"srt") ?? .data],allowsMultipleSelection:true) { result in
                switch result {
                case .success(let urls):Task { await model.importFiles(urls) }
                case .failure: model.errorMessage="文件选择失败，请重新选择。"
                }
            }
    }
}
struct HomeView: View {
    @EnvironmentObject private var model: IOSAppModel
    @Environment(\.lingoTheme) private var theme
    let open: (ContentItem) -> Void
    @State private var search=""
    @State private var filter="全部"
    private var filtered: [ContentItem] { model.items.filter { $0.matches(filter) && (search.isEmpty || $0.title.localizedCaseInsensitiveContains(search)) } }
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:0) {
                LingoPageHeader("Lingoholism")
                LingoSearchField(prompt:"搜索视频与播客",text:$search).padding(.top,LingoSpacing.grid)
                Text("连续 \(model.statistics.streak) 天 · 今日 \(Int(model.statistics.todaySeconds/60)) 分钟 · 本周 \(Int(model.statistics.weekSeconds/60)) 分钟 · \(model.words) 词")
                    .font(.footnote).foregroundStyle(theme.textSecondary).padding(.top,LingoSpacing.cardGap)
                LibraryStatus().padding(.top,LingoSpacing.grid)
                ContentFilters(filter:$filter).padding(.top,LingoSpacing.elementGap)
                if search.isEmpty,filter == "全部" {
                    LingoSectionTitle("继续学习")
                    if let recent=model.recent { ContentRow(item:recent) { open(recent) } }
                    else { EmptyState(title:"还没有播放记录",detail:"从资料库选择内容开始；Learn 首次进入也会展示资料库。",symbol:"play.circle") }
                    let popular=model.items.filter { $0.weekSeconds>0 }.sorted { $0.weekSeconds>$1.weekSeconds }
                    if !popular.isEmpty {
                        LingoSectionTitle("本周常学")
                        ForEach(Array(popular.prefix(3))) { item in ContentRow(item:item) { open(item) } }
                    }
                }
                LingoSectionTitle(search.isEmpty ? "我的内容" : "搜索结果")
                if filtered.isEmpty { EmptyState(title:"暂无内容",detail:"前往 Library 导入媒体，或通过右上角齿轮设置 R2。") }
                ForEach(filtered) { item in ContentRow(item:item) { open(item) } }
            }.padding(.horizontal,LingoSpacing.pageHorizontal).padding(.bottom,LingoSpacing.sectionVertical)
        }.background(theme.surface).scrollDismissesKeyboard(.interactively)
            .refreshable { await model.refresh() }
    }
}
