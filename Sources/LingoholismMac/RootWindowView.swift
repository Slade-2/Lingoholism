import SwiftUI
import AppKit
import LingoCore

struct RootWindowView: View {
    @EnvironmentObject var model: AppModel
    @State private var search=false
    @State private var hoveredRoute: Route?
    @State private var keyboardFocusVisible=false
    @State private var startupFinished=false
    @FocusState private var focusedRoute: Route?
    var body: some View {
        HStack(spacing:0) {
            sidebar.frame(width:model.sidebarCollapsed ? LingoLayout.sidebarCompact : LingoLayout.sidebar)
            Rectangle().fill(LingoColors.border).frame(width:1)
            VStack(spacing:0) {
                toolbar.frame(height:LingoLayout.toolbarHeight)
                Rectangle().fill(LingoColors.border).frame(height:1)
                if let error=model.startupError {
                    StatePanel(state:.error,title:"本地数据暂时不可用",detail:error,actionTitle:"重试",action:{ model.reload() }).padding(LingoSpacing.s8)
                } else { content.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading) }
                if let error=model.persistenceError { Text(error).font(LingoTypography.body).foregroundStyle(LingoColors.danger).padding(LingoSpacing.s3) }
            }
        }.font(LingoTypography.body).foregroundStyle(LingoColors.textPrimary).background(LingoColors.surface)
            .overlay(alignment:.topTrailing) { if model.syncing { HStack { ProgressView().controlSize(.small);Text("正在同步学习数据…") }.font(LingoTypography.supporting).padding(LingoSpacing.s3).background(LingoColors.surface).padding(LingoSpacing.s4).allowsHitTesting(false) } }
            .overlay(alignment:.bottom) { if let notice=model.syncNotice { Text(notice).font(LingoTypography.supporting).padding(LingoSpacing.s3).background(LingoColors.surface).clipShape(RoundedRectangle(cornerRadius:LingoRadius.card)).padding(LingoSpacing.s4).allowsHitTesting(false) } }
            .ignoresSafeArea(.container,edges:.top)
            .task { await model.syncNow();await model.startContent();model.watchSyncConnectivity();startupFinished=true }
            .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) { _ in if startupFinished { Task { await model.syncNow() } } }
            .onChange(of:model.route) { _,_ in model.lookup.close(allowResume:false);model.lookup.hideHover();model.refreshVocabulary() }
            .onChange(of:model.speed) { _,value in model.playback.rate=Float(value) }
            .alert("无法播放原句",isPresented:Binding(get:{model.replayError != nil},set:{if !$0 { model.replayError=nil }})) { Button("好") { model.replayError=nil } } message: { Text(model.replayError ?? "") }
            .preferredColorScheme(.light)
            .background(FocusInputObserver(keyboardFocusVisible:$keyboardFocusVisible))
            .sheet(isPresented:$search) { GlobalSearchView().environmentObject(model) }
            .background(Button("") { search=true }.keyboardShortcut("k",modifiers:.command).hidden())
    }
    private var sidebar: some View {
        VStack(alignment:model.sidebarCollapsed ? .center : .leading,spacing:LingoSpacing.s6) {
            HStack(spacing:LingoSpacing.s2) {
                AppBrandIcon()
                if !model.sidebarCollapsed { Text("Lingoholism").font(LingoTypography.cardTitle) }
            }.padding(.horizontal,model.sidebarCollapsed ? 0 : LingoSpacing.s2).padding(.top,LingoLayout.toolbarHeight)
            VStack(spacing:LingoSpacing.s1) {
                ForEach(Route.navigation) { route in
                    Button { model.route=route } label: {
                        HStack(spacing:LingoSpacing.s2) {
                            Image(systemName:route.symbol)
                            if !model.sidebarCollapsed { Text(route.title) }
                        }.font(.system(size:13,weight:active(route) ? .semibold : .regular))
                            .frame(maxWidth:.infinity,alignment:model.sidebarCollapsed ? .center : .leading).padding(.horizontal,model.sidebarCollapsed ? 0 : LingoSpacing.s3).frame(height:40)
                            .foregroundStyle(active(route) ? LingoColors.brandText : LingoColors.textSecondary)
                            .background(active(route) || hoveredRoute == route ? LingoColors.brandSoft : .clear).clipShape(RoundedRectangle(cornerRadius:LingoRadius.control))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                        .focusable()
                        .focused($focusedRoute,equals:route)
                        .focusEffectDisabled()
                        .onHover { hoveredRoute = $0 ? route : nil }
                        .overlay(RoundedRectangle(cornerRadius:LingoRadius.control).stroke(keyboardFocusVisible && focusedRoute == route ? LingoColors.brandText : .clear,lineWidth:2).allowsHitTesting(false))
                        .accessibilityLabel(route.title).accessibilityAddTraits(active(route) ? .isSelected : []).help(route.title)
                }
            }
            Spacer()
            if model.sidebarCollapsed {
                Image(systemName:"flame").foregroundStyle(LingoColors.textSecondary).help("连续学习 \(model.stats.streak) 天")
                Image(systemName:"internaldrive").foregroundStyle(LingoColors.textSecondary).help("本地优先 · 自用版")
            } else {
                VStack(alignment:.leading,spacing:LingoSpacing.s2) {
                    Label("\(model.stats.streak) 天",systemImage:"flame").font(LingoTypography.cardTitle)
                    Text("连续学习记录").font(LingoTypography.supporting).foregroundStyle(LingoColors.textSecondary)
                    if model.reminder && model.due>0 { Text("今天有 \(model.due) 个词待复习").font(LingoTypography.supporting).foregroundStyle(LingoColors.brandText) }
                }.padding(LingoSpacing.s4).frame(maxWidth:.infinity,alignment:.leading).background(LingoColors.surface).clipShape(RoundedRectangle(cornerRadius:LingoRadius.card))
                Label("本地优先 · 自用版",systemImage:"internaldrive").font(LingoTypography.supporting).foregroundStyle(LingoColors.textSecondary)
            }
        }.padding(LingoSpacing.s3).padding(.bottom,LingoSpacing.s3).background(LingoColors.sidebar)
    }
    private func active(_ route: Route) -> Bool { model.route == route || (route == .library && [.video,.word].contains(model.route)) || (route == .podcasts && model.route == .audio) }
    private var toolbar: some View {
        HStack(spacing:LingoSpacing.s4) {
            Button { model.toggleSidebar() } label: {
                Image(systemName:"sidebar.left").font(.system(size:16)).frame(width:32,height:32).contentShape(Rectangle())
            }.buttonStyle(.plain).help(model.sidebarCollapsed ? "展开侧栏" : "收起侧栏")
                .accessibilityLabel(model.sidebarCollapsed ? "展开侧栏" : "收起侧栏")
            Text("Lingoholism").font(LingoTypography.cardTitle)
            Image(systemName:"chevron.right").foregroundStyle(LingoColors.textTertiary)
            Text(model.route.title).foregroundStyle(LingoColors.textSecondary)
            Spacer()
            Button { search=true } label: {
                HStack { Image(systemName:"magnifyingglass"); Text("搜索媒体、词汇…"); Spacer(); Text("⌘ K").font(LingoTypography.caption) }
                    .foregroundStyle(LingoColors.textTertiary).padding(LingoSpacing.s3).frame(width:300).background(LingoColors.surfaceSubtle).clipShape(RoundedRectangle(cornerRadius:LingoRadius.field)).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("全局搜索，Command K")
            Spacer()
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--show-m1-views") {
            Menu("M1 视图检查") { ForEach(Route.allCases) { route in Button(route.title) { model.route=route } } }.menuStyle(.borderlessButton).fixedSize()
            }
            #endif
        }.padding(.horizontal,LingoSpacing.s8).background(WindowDragRegion())
    }
    @ViewBuilder private var content: some View {
        switch model.route {
        case .home: HomeView()
        case .library: LibraryView()
        case .podcasts: PodcastsView()
        case .video,.word: PlayerPage(audio:false)
        case .audio: PlayerPage(audio:true)
        case .vocabulary: VocabularyView()
        case .review: ReviewView(session:model.review)
        case .settings: SettingsView()
        }
    }
}

struct AppBrandIcon: View {
    static let resourceURL: URL? = {
        if let url=Bundle.main.url(forResource:"Lingoholism",withExtension:"icns") { return url }
        #if LINGO_VISUAL_QA
        return URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Resources/Lingoholism.icns")
        #else
        return nil
        #endif
    }()
    static let image=resourceURL.flatMap { NSImage(contentsOf:$0) }
    var body: some View {
        if let image=Self.image {
            Image(nsImage:image).resizable().scaledToFit().frame(width:28,height:28).help("Lingoholism").accessibilityLabel("Lingoholism")
        }
    }
}
struct GlobalSearchView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var query=""
    @FocusState private var focused: Bool
    var body: some View {
        VStack(alignment:.leading,spacing:LingoSpacing.s5) {
            HStack { Text("全局搜索").font(LingoTypography.sectionTitle); Spacer(); Button("关闭") { dismiss() }.keyboardShortcut(.cancelAction) }
            LingoSearchField(prompt:"媒体标题或生词",text:$query).focused($focused)
            if media.isEmpty && words.isEmpty {
                StatePanel(title:"没有找到结果",detail:"试试媒体标题、词条或释义。")
            } else {
                ScrollView { VStack(alignment:.leading,spacing:LingoSpacing.s3) {
                    ForEach(media) { item in
                        Button { model.openContent(item);dismiss() } label: { Label(item.title,systemImage:item.kind == .audio ? "headphones" : "play.rectangle").frame(maxWidth:.infinity,alignment:.leading) }.buttonStyle(LingoButtonStyle())
                    }
                    ForEach(words) { word in
                        Button { model.selectedVocabularyID=word.id;model.route = .vocabulary;dismiss() } label: { Label("\(word.lemma) · \(word.chinese)",systemImage:"book").lineLimit(2).frame(maxWidth:.infinity,alignment:.leading) }.buttonStyle(LingoButtonStyle())
                    }
                } }.frame(maxHeight:320)
            }
        }.padding(LingoSpacing.s6).frame(width:560).onAppear { focused=true }
    }
    private var media: [LingoCore.ContentItem] { model.mediaItems.filter { query.isEmpty || $0.title.localizedCaseInsensitiveContains(query) } }
    private var words: [LingoCore.VocabularyRecord] { model.vocabulary.filter { query.isEmpty || [$0.lemma,$0.displayForm,$0.chinese,$0.english].contains(where:{$0.localizedCaseInsensitiveContains(query)}) } }

}

/// Window-scoped focus-visible semantics; observe input without consuming any events.
private struct FocusInputObserver: NSViewRepresentable {
    @Binding var keyboardFocusVisible: Bool
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> NSView {
        let view=NSView()
        context.coordinator.view=view
        context.coordinator.monitor=NSEvent.addLocalMonitorForEvents(matching:[.keyDown,.leftMouseDown,.rightMouseDown,.otherMouseDown]) { [weak coordinator=context.coordinator] event in
            guard let coordinator,let window=coordinator.view?.window,event.window === window else { return event }
            if event.type != .keyDown { coordinator.owner.keyboardFocusVisible=false }
            else if [48,123,124,125,126].contains(event.keyCode) { coordinator.owner.keyboardFocusVisible=true }
            return event
        }
        return view
    }
    func updateNSView(_ nsView: NSView,context: Context) { context.coordinator.owner=self }
    static func dismantleNSView(_ nsView: NSView,coordinator: Coordinator) {
        if let monitor=coordinator.monitor { NSEvent.removeMonitor(monitor) }
    }
    final class Coordinator {
        var owner: FocusInputObserver
        weak var view: NSView?
        var monitor: Any?
        init(_ owner: FocusInputObserver) { self.owner=owner }
    }
}
