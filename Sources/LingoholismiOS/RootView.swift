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
                        case .learn:
                            if let item=model.selectedContent ?? model.recent { ContentDetail(item:item) }
                            else { LibraryView(open:open) }
                        case .vocabulary: VocabularyEntryView()
                        case .review:
                            ScrollView {
                                VStack(alignment:.leading,spacing:LingoSpacing.cardGap) {
                                    Text("到期待复习：\(model.due)").font(.title2.bold())
                                    EmptyState(title:"复习入口已就绪",detail:"四档 Again / Hard / Good / Easy 复习将在 I3 接入。当前数量来自本机用户库。",symbol:"checkmark.square")
                                    Button("前往词汇本") { tab = .vocabulary }.buttonStyle(LingoButtonStyle(primary:true))
                                }.padding(LingoSpacing.pageHorizontal)
                            }.navigationTitle("复习")
                        }
                        }
                    }.frame(maxWidth:.infinity,maxHeight:.infinity).background(theme.canvas).foregroundStyle(theme.textPrimary)
                        .toolbar {
                            ToolbarItem(placement:.topBarTrailing) {
                                NavigationLink { IOSSettingsView() } label: {
                                    Image(systemName:"person.crop.circle").font(.title2)
                                        .frame(minWidth:LingoControl.minimumHitArea,minHeight:LingoControl.minimumHitArea).contentShape(Circle())
                                }.accessibilityLabel("个人设置")
                            }
                        }
                }.tabItem { Label(destination.title,systemImage:destination.symbol) }.tag(destination)
            }
        }.tint(theme.brandText)
            .toolbarBackground(theme.surface,for:.tabBar)
            .toolbarBackground(.visible,for:.tabBar)
    }
    private func open(_ item: ContentItem) { model.selectedContentID=item.id;tab = .learn }
}
struct LibraryStatus: View {
    @EnvironmentObject private var model: IOSAppModel
    @Environment(\.lingoTheme) private var theme
    var body: some View {
        VStack(alignment:.leading,spacing:LingoSpacing.elementGap) {
            HStack {
                if model.loading { ProgressView().tint(theme.brandText);Text("正在同步…") }
                else { Label(model.endpoint.isEmpty ? "在设置中连接 R2" : "R2 只读资料库",systemImage:"cloud") }
                Spacer()
                Button("刷新") { Task { await model.refresh() } }.buttonStyle(LingoButtonStyle()).disabled(model.loading || model.endpoint.isEmpty)
            }
            if model.stale { Label("缓存索引 · 数据可能过期",systemImage:"wifi.slash").foregroundStyle(theme.textPrimary).padding(LingoSpacing.elementGap).background(theme.warningFill,in:RoundedRectangle(cornerRadius:LingoRadius.field)) }
            if let date=model.fetchedAt { Text("最近成功同步：\(date.formatted(date:.abbreviated,time:.shortened))").font(.caption).foregroundStyle(theme.textSecondary) }
            if let message=model.contentMessage { Text(message).font(.subheadline).foregroundStyle(theme.textSecondary).textSelection(.enabled) }
            if let error=model.errorMessage { Text(error).font(.subheadline).foregroundStyle(theme.danger).textSelection(.enabled) }
        }.font(.subheadline).lingoCard()
    }
}
struct ContentFilters: View {
    @Environment(\.lingoTheme) private var theme
    @Binding var filter: String
    var body: some View {
        ScrollView(.horizontal,showsIndicators:false) {
            HStack(spacing:LingoSpacing.elementGap) {
                ForEach(["全部","视频","播客","继续学习","初级","中级","高级"],id:\.self) { value in
                    Button { filter=value } label: {
                        Text(value).font(.subheadline.weight(.medium))
                            .padding(.horizontal,LingoSpacing.cardPadding)
                            .frame(minHeight:LingoControl.minimumHitArea)
                            .foregroundStyle(filter == value ? theme.brandText : theme.textSecondary)
                            .background(filter == value ? theme.brandSoft : theme.surface,in:Capsule())
                            .contentShape(Capsule())
                    }.buttonStyle(.plain).accessibilityAddTraits(filter == value ? .isSelected : [])
                }
            }
        }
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
            LazyVStack(alignment:.leading,spacing:LingoSpacing.cardGap) {
                LibraryStatus()
                Button { choosing=true } label: { Label(model.importing ? "正在复制到 App…" : "导入本地媒体",systemImage:"plus") }.buttonStyle(LingoButtonStyle(primary:true)).disabled(model.importing)
                Text("媒体将复制进 App。可同时选择同名 .en.srt / .zh.srt 与封面；普通 .srt 不自动指定语言。").font(.caption).foregroundStyle(theme.textSecondary)
                ContentFilters(filter:$filter)
                if filtered.isEmpty { EmptyState(title:model.items.isEmpty ? "资料库为空" : "没有匹配的内容",detail:model.items.isEmpty ? "连接你的 R2 资料库，或从文件 App 导入视频与音频。" : "尝试其他关键词或筛选。") }
                ForEach(filtered) { item in ContentRow(item:item) { open(item) } }
            }.padding(LingoSpacing.pageHorizontal)
        }.navigationTitle("资料库")
            .searchable(text:$search,prompt:"搜索资料库")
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
            LazyVStack(alignment:.leading,spacing:LingoSpacing.sectionVertical) {
                VStack(alignment:.leading,spacing:LingoSpacing.elementGap) {
                    Text("用每一段内容，积累真实进步。").font(.subheadline).foregroundStyle(theme.textSecondary)
                    ContentFilters(filter:$filter)
                }
                HStack(spacing:LingoSpacing.cardGap) {
                    Image(systemName:"flame").font(.title).foregroundStyle(theme.brandText)
                    VStack(alignment:.leading) {
                        Text("连续学习 \(model.statistics.streak) 天").font(.headline)
                        Text("本周 \(Int(model.statistics.weekSeconds/60)) 分钟 · 已收录 \(model.words) 词").font(.subheadline).foregroundStyle(theme.textSecondary)
                    }
                }.lingoCard()
                LibraryStatus()
                if search.isEmpty,filter == "全部" {
                    Text("继续学习").font(.title2.bold())
                    if let recent=model.recent { ContentRow(item:recent) { open(recent) } }
                    else { EmptyState(title:"还没有播放记录",detail:"从资料库选择内容开始；Learn 首次进入也会展示资料库。",symbol:"play.circle") }
                    let popular=model.items.filter { $0.weekSeconds>0 }.sorted { $0.weekSeconds>$1.weekSeconds }
                    if !popular.isEmpty {
                        Text("本周常学").font(.title2.bold())
                        ForEach(Array(popular.prefix(3))) { item in ContentRow(item:item) { open(item) } }
                    }
                }
                Text(search.isEmpty ? "我的内容" : "搜索结果").font(.title2.bold())
                if filtered.isEmpty { EmptyState(title:"暂无内容",detail:"前往 Library 导入媒体，或通过右上角头像设置 R2。") }
                ForEach(filtered) { item in ContentRow(item:item) { open(item) } }
            }.padding(LingoSpacing.pageHorizontal)
        }.navigationTitle("Lingoholism")
            .searchable(text:$search,prompt:"搜索视频与播客")
            .refreshable { await model.refresh() }
    }
}
struct ContentDetail: View {
    @Environment(\.lingoTheme) private var theme
    let item: ContentItem
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:LingoSpacing.sectionVertical) {
                MediaArtwork(item:item).aspectRatio(16/9,contentMode:.fit).clipShape(RoundedRectangle(cornerRadius:LingoRadius.card))
                Text(item.title).font(.title2.bold())
                ContentMetadata(item:item)
                if item.lastPlayed != nil { Text("已保存位置：\(item.positionMs/60000):\(String(format:"%02d",(item.positionMs/1000)%60))").foregroundStyle(theme.textSecondary) }
                EmptyState(title:"内容已就绪",detail:"I1 提供真实资料库与内容路由。视频 / 音频播放器和字幕点词将在 I2 接入，不会为打开详情生成播放记录。",symbol:item.kind == .audio ? "headphones" : "play.rectangle")
            }.padding(LingoSpacing.pageHorizontal)
        }.navigationTitle("Learn").navigationBarTitleDisplayMode(.inline)
    }
}
