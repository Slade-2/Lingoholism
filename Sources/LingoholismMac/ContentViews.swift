import SwiftUI
import LingoCore

struct ContentStatusView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(alignment:.leading,spacing:LingoSpacing.s2) {
            HStack {
                Label((model.contentLoading || model.importing) ? "正在同步/导入…" : model.r2Status,systemImage:"cloud")
                Spacer()
                Text("最近同步：\(model.lastSync)").font(LingoTypography.supporting)
                Button("刷新 R2") { Task { await model.refreshContent() } }.buttonStyle(LingoButtonStyle()).disabled(model.contentLoading)
            }
            if model.cachedIndex { Label("缓存索引 · 数据可能过期",systemImage:"wifi.slash").foregroundStyle(LingoColors.warning) }
            if let error=model.contentError { HStack { Text(error).foregroundStyle(LingoColors.danger);Button(model.contentErrorIsLocal ? "重新导入" : "重试") { if model.contentErrorIsLocal { model.importFiles() } else { Task { await model.refreshContent() } } }.buttonStyle(LingoButtonStyle()) } }
        }.font(LingoTypography.body).padding(LingoSpacing.s4).background(LingoColors.surfaceSubtle).clipShape(RoundedRectangle(cornerRadius:LingoRadius.card))
    }
}
struct ContentGrid: View {
    let items: [ContentItem]
    var minimumWidth: CGFloat=300
    var body: some View {
        if items.isEmpty { StatePanel(title:"暂无符合条件的内容",detail:"导入本地文件或刷新 R2 资料库。") }
        else { LazyVGrid(columns:[GridItem(.adaptive(minimum:minimumWidth),spacing:LingoLayout.cardGap)],spacing:LingoLayout.cardGap) { ForEach(items) { item in ContentTile(item:item) } } }
    }
}
struct ContentTile: View {
    @EnvironmentObject var model: AppModel
    let item: ContentItem
    @State private var edit=false
    @State private var remove=false
    @State private var difficulty=""
    @State private var category=""
    var body: some View {
        VStack(alignment:.leading,spacing:LingoSpacing.s3) {
            Button { model.openContent(item) } label: {
                VStack(alignment:.leading,spacing:LingoSpacing.s3) {
                    ContentArtwork(item:item).aspectRatio(1.5,contentMode:.fit).clipShape(RoundedRectangle(cornerRadius:LingoRadius.card))
                    HStack(alignment:.top) { Text(item.title).font(LingoTypography.cardTitle).lineLimit(2);Spacer(minLength:4);Image(systemName:item.kind == .audio ? "headphones" : "play.rectangle") }.frame(height:36,alignment:.top)
                    HStack(spacing:LingoSpacing.s1) {
                        MediaTag(text:item.source == .r2 ? "R2" : "本地",tone:item.source == .r2 ? .blue : .neutral)
                        MediaTag(text:item.kind == .video ? "视频" : "音频",tone:item.kind == .video ? .blue : .audio)
                        MediaTag(text:(item.category?.isEmpty == false ? item.category! : "未分类"),tone:.neutral).frame(maxWidth:.infinity,alignment:.leading)
                        if let difficulty=item.difficulty { MediaTag(text:difficulty,tone:.neutral) }
                    }.frame(height:24)
                    VStack(alignment:.leading,spacing:LingoSpacing.s2) {
                        ProgressView(value:item.progress ?? 0).tint(LingoColors.brand)
                        Text(item.progress.map { "\(Int($0*100))% · 剩余 \(time(item.remainingMs))" } ?? "时长 \(time(item.durationMs)) · 尚无播放进度").font(LingoTypography.supporting).lineLimit(1)
                    }.frame(height:36,alignment:.top)
                    HStack(spacing:LingoSpacing.s1) {
                        if item.englishKey == nil { MediaTag(text:"缺英文字幕",tone:.warning) }
                        if item.chineseKey == nil { MediaTag(text:"缺中文字幕",tone:.warning) }
                        if item.missing { MediaTag(text:"文件缺失",tone:.warning) }
                    }.frame(height:24)

                }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityElement(children:.ignore).accessibilityAddTraits(.isButton).accessibilityLabel("\(item.title)，\(item.source == .r2 ? "R2" : "本地")")
            HStack {
                if item.source == .local {
                    Button("编辑") { difficulty=item.difficulty ?? "";category=item.category ?? "";edit=true }.buttonStyle(LingoButtonStyle())
                    if item.missing { Button("重新定位") { model.relocate(item) }.buttonStyle(LingoButtonStyle()) }
                    Spacer();Button("移除") { remove=true }.buttonStyle(LingoButtonStyle())
                }
            }.frame(height:32)
        }.padding(LingoSpacing.s3).background {
            Button { model.openContent(item) } label: {
                RoundedRectangle(cornerRadius:LingoRadius.card).fill(LingoColors.surface).contentShape(Rectangle())
            }.buttonStyle(.plain).focusable(false).accessibilityHidden(true)
        }.clipShape(RoundedRectangle(cornerRadius:LingoRadius.card)).overlay(RoundedRectangle(cornerRadius:LingoRadius.card).stroke(LingoColors.border,lineWidth:1))
            .confirmationDialog("从资料库移除？原文件不会删除。",isPresented:$remove) { Button("移除记录",role:.destructive) { model.removeContent(item) } }
            .sheet(isPresented:$edit) {
                VStack(alignment:.leading,spacing:LingoSpacing.s4) {
                    Text(item.title).font(LingoTypography.sectionTitle)
                    Picker("难度",selection:$difficulty) { ForEach(["","初级","中级","高级"],id:\.self) { Text($0.isEmpty ? "未设置" : $0).tag($0) } }
                    TextField("分类（可留空）",text:$category)
                    HStack { Button("取消") { edit=false }.keyboardShortcut(.cancelAction);Button("保存") { model.editContent(item,difficulty:difficulty,category:category);edit=false }.buttonStyle(LingoButtonStyle(primary:true)) }
                }.padding(LingoSpacing.s6).frame(width:360)
            }
    }
    private func time(_ ms: Int?) -> String { guard let ms else { return "未知" };return String(format:"%d:%02d",ms/60000,(ms/1000)%60) }
}

struct ContentArtwork: View {
    let item: ContentItem
    var body: some View {
        Rectangle().fill(LingoColors.brandSoft).overlay {
            if let path=item.coverPath,let image=NSImage(contentsOfFile:path) { Image(nsImage:image).resizable().scaledToFit() }
            else { Image(systemName:item.kind == .audio ? "headphones" : "play.rectangle").font(.largeTitle).foregroundStyle(LingoColors.brand) }
        }
    }
}
struct PodcastFeatured: View {
    @EnvironmentObject var model: AppModel
    let item: ContentItem
    var body: some View {
        SurfaceCard {
            HStack(spacing:LingoSpacing.s6) {
                ContentArtwork(item:item).frame(width:158,height:158).clipShape(RoundedRectangle(cornerRadius:LingoRadius.card))
                VStack(alignment:.leading,spacing:LingoSpacing.s3) {
                    Text("最近在听").font(LingoTypography.caption).foregroundStyle(LingoColors.brandText)
                    Text(item.title).font(LingoTypography.pageTitle).lineLimit(2)
                    Text("\(item.source == .r2 ? "R2" : "本地") · \(item.category ?? "未分类")").foregroundStyle(LingoColors.textSecondary)
                    Button("打开音频") { model.openContent(item) }.buttonStyle(LingoButtonStyle(primary:true))
                };Spacer()
            }
        }
    }
}
struct PodcastEpisodeList: View {
    @EnvironmentObject var model: AppModel
    let items: [ContentItem]
    var body: some View {
        if items.isEmpty { StatePanel(title:"暂无音频",detail:"导入音频或刷新 R2 资料库。") }
        else {
            SurfaceCard {
                VStack(spacing:LingoSpacing.s3) {
                    ForEach(items) { item in
                        HStack(spacing:LingoSpacing.s4) {
                            ContentArtwork(item:item).frame(width:48,height:48).clipShape(RoundedRectangle(cornerRadius:LingoRadius.control))
                            VStack(alignment:.leading,spacing:LingoSpacing.s2) {
                                Text(item.title).font(LingoTypography.cardTitle).lineLimit(2)
                                Text("\(item.source == .r2 ? "R2" : "本地") · \(item.category ?? "未分类") · \(item.durationMs.map { "\($0/60000) 分钟" } ?? "时长未知")").font(LingoTypography.supporting).foregroundStyle(item.source == .r2 ? LingoColors.brandText : LingoColors.textSecondary)
                                if item.englishKey == nil || item.chineseKey == nil || item.missing { Text([item.englishKey == nil ? "缺英文字幕" : nil,item.chineseKey == nil ? "缺中文字幕" : nil,item.missing ? "文件缺失" : nil].compactMap { $0 }.joined(separator:" · ")).font(LingoTypography.caption).foregroundStyle(LingoColors.warning) }
                            };Spacer()
                            Button("打开") { model.openContent(item) }.buttonStyle(LingoButtonStyle())
                        }.frame(minHeight:64)
                        if item.id != items.last?.id { Divider() }
                    }
                }
            }
        }
    }
}

struct MediaTag: View {
    enum Tone { case blue,neutral,audio,warning }
    let text: String
    let tone: Tone
    var body: some View {
        Text(text).font(LingoTypography.caption).lineLimit(1)
            .padding(.horizontal,LingoSpacing.s2).frame(height:22)
            .foregroundStyle(tone == .blue ? LingoColors.brandText : tone == .neutral ? LingoColors.textSecondary : LingoColors.textPrimary)
            .background(tone == .blue ? LingoColors.brandSoft : tone == .audio ? LingoColors.success.opacity(0.12) : tone == .warning ? LingoColors.warning.opacity(0.14) : LingoColors.canvas)
            .clipShape(Capsule())
    }
}
