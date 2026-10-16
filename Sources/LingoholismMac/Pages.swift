import SwiftUI
import LingoCore

struct HomeView: View {
    @EnvironmentObject var model: AppModel
    @State private var filter="全部"
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:LingoSpacing.s6) {
                HStack {
                    VStack(alignment:.leading,spacing:LingoSpacing.s3) {
                        Text("YOUR ENGLISH JOURNEY").font(LingoTypography.caption).tracking(1).foregroundStyle(LingoColors.brandText)
                        Text("今天，也在故事里学英语。").font(LingoTypography.pageTitle)
                        Text("每一句真实表达，都是一次进步。").foregroundStyle(LingoColors.textSecondary)
                        Button("探索资料库") { model.route = .library }.buttonStyle(LingoButtonStyle(primary:true))
                    }
                    Spacer()
                    SurfaceCard { VStack(alignment:.leading,spacing:LingoSpacing.s2) { Text("本周学习时间").foregroundStyle(LingoColors.textSecondary); Text("\(Int(model.stats.weekSeconds/60)) 分钟").font(LingoTypography.pageTitle).foregroundStyle(LingoColors.brandText); Text("按实际播放时长计算").font(LingoTypography.supporting).foregroundStyle(LingoColors.textSecondary) } }
                }.padding(LingoSpacing.s7).background(LingoColors.brandSoft.opacity(0.5)).clipShape(RoundedRectangle(cornerRadius:LingoRadius.highlight))
                ChipBar(values:["全部","视频","播客","初级","中级","高级"],selection:$filter)
                section("继续学习","Continue Learning")
                ContentStatusView()
                if model.mediaItems.contains(where: { $0.matches(filter) && $0.matches("继续学习") }) {
                    ContentGrid(items:model.mediaItems.filter { $0.matches(filter) && $0.matches("继续学习") },minimumWidth:220)
                } else { StatePanel(title:"从一部喜欢的剧开始",detail:"尚无未完成的播放进度。导入文件后可在资料库查看。",actionTitle:"查看资料库",action:{ model.route = .library }) }
                section("本周热门","按本周实际播放时长排序")
                if model.mediaItems.contains(where: { $0.matches(filter) && $0.weekSeconds>0 }) {
                    ContentGrid(items:model.mediaItems.filter { $0.matches(filter) && $0.weekSeconds>0 }.sorted { $0.weekSeconds>$1.weekSeconds },minimumWidth:220)
                } else { StatePanel(title:"这一周还没有播放记录",detail:"榜单只按实际播放时长计算。") }
                section("学习概览","最近 7 天")
                HStack(alignment:.top,spacing:LingoLayout.cardGap) {
                    SurfaceCard {
                        VStack(alignment:.leading,spacing:LingoSpacing.s3) {
                            Text("近 7 天学习趋势").foregroundStyle(LingoColors.textSecondary)
                            HStack(alignment:.bottom,spacing:LingoSpacing.s3) {
                                ForEach(Array(model.stats.lastSevenDays.enumerated()),id:\.offset) { item in
                                    VStack { Text("\(Int(item.element/60))").font(LingoTypography.caption); Rectangle().fill(LingoColors.brandSoft).frame(height:max(2,60*item.element/max(1,model.stats.lastSevenDays.max() ?? 1))); Text(Calendar.current.date(byAdding:.day,value:item.offset-6,to:Date())!.formatted(.dateTime.day())).font(LingoTypography.caption) }
                                }
                            }.frame(height:70)
                        }.frame(maxWidth:.infinity,alignment:.leading)
                    }
                    metric("已收藏词汇",model.words)
                    metric("今日待复习",model.due)
                }
            }.padding(LingoSpacing.s8)
        }
    }
    private func section(_ title: String,_ caption: String) -> some View { HStack { Text(title).font(LingoTypography.sectionTitle); Text(caption).font(LingoTypography.supporting).foregroundStyle(LingoColors.textSecondary) } }
    private func metric(_ title: String,_ count: Int) -> some View { SurfaceCard { VStack(alignment:.leading,spacing:LingoSpacing.s4) { Text(title).foregroundStyle(LingoColors.textSecondary); Text("\(count)").font(LingoTypography.pageTitle); Text("来自本地学习记录").font(LingoTypography.supporting).foregroundStyle(LingoColors.textSecondary) }.frame(maxWidth:.infinity,alignment:.leading) } }
}
struct LibraryView: View {
    @EnvironmentObject var model: AppModel
    @State private var filter="全部"
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:LingoSpacing.s6) {
                PageHeading(title:"我的资料库",subtitle:"在喜欢的故事中，积累真正用得上的英语。")
                HStack { ChipBar(values:["全部","继续学习","视频","播客"],selection:$filter);Spacer();Button("导入本地文件") { model.importFiles() }.buttonStyle(LingoButtonStyle()) }
                ContentStatusView()
                Text("\(model.mediaItems.filter { $0.matches(filter) }.count) 个内容").font(LingoTypography.sectionTitle)
                ContentGrid(items:model.mediaItems.filter { $0.matches(filter) })
            }.padding(LingoSpacing.s8)
        }.onDrop(of:["public.file-url"],isTargeted:nil) { providers in
            Task {
                var urls: [URL]=[]
                for provider in providers {
                    let url: URL?=await withCheckedContinuation { continuation in _=provider.loadObject(ofClass:URL.self) { url,_ in continuation.resume(returning:url) } }
                    if let url { urls.append(url) }
                }
                await model.importURLs(urls)
            }
            return !providers.isEmpty
        }
    }
}
struct PodcastsView: View {
    @EnvironmentObject var model: AppModel
    private var audio: [ContentItem] { model.mediaItems.filter { $0.kind == .audio } }
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:LingoSpacing.s6) {
                HStack { PageHeading(title:"播客 · Podcasts",subtitle:"随时随地，从真实声音中听懂英语。");Button("导入音频") { model.importFiles(audioOnly:true) }.buttonStyle(LingoButtonStyle()) }
                ContentStatusView()
                Text("最近在听").font(LingoTypography.sectionTitle)
                if let recent=audio.first(where: { $0.lastPlayed != nil }) { PodcastFeatured(item:recent) }
                else { StatePanel(title:"还没有收听记录",detail:"首次播放后，最近收听的音频会显示在这里。") }
                Text("全部音频").font(LingoTypography.sectionTitle)
                PodcastEpisodeList(items:audio)
            }.padding(LingoSpacing.s8)
        }
    }
}
struct VideoSkeletonView: View {
    @EnvironmentObject var model: AppModel
    let showWord: Bool
    @State private var cinema=false
    @State private var tab="词汇"
    var body: some View {
        HStack(alignment:.top,spacing:0) {
            ScrollView {
                VStack(alignment:.leading,spacing:LingoSpacing.s4) {
                    HStack { Text(model.selectedMedia?.title ?? "视频学习").font(LingoTypography.sectionTitle); Spacer(); Button(cinema ? "学习模式" : "影院模式") { cinema.toggle() }.buttonStyle(LingoButtonStyle()) }
                    ZStack {
                        RoundedRectangle(cornerRadius:LingoRadius.card).fill(LingoColors.textPrimary)
                        VStack(spacing:LingoSpacing.s4) { Image(systemName:"play.rectangle").font(.system(size:44)); Text(model.selectedMedia?.title ?? "尚未选择视频").font(LingoTypography.sectionTitle); Text("M1 页面骨架 · 播放器尚未接入").font(LingoTypography.supporting) }.foregroundStyle(LingoColors.surface)
                        if showWord { DictionaryCheckView().frame(width:LingoLayout.wordPopoverWidth).padding(LingoSpacing.s4) }
                    }.aspectRatio(LingoLayout.videoStageAspectRatio,contentMode:.fit)
                    HStack { Label("00:00 / --:--",systemImage:"backward.end"); Spacer(); Label("播放尚未接入",systemImage:"play.fill"); Spacer(); Text("\(model.speed,specifier:"%.2f")x") }.foregroundStyle(LingoColors.textSecondary).padding(LingoSpacing.s3).background(LingoColors.surfaceSubtle).clipShape(RoundedRectangle(cornerRadius:LingoRadius.control))
                    Text("逐句字幕 Transcript").font(LingoTypography.sectionTitle)
                    StatePanel(title:"暂无字幕",detail:"选择媒体后，字幕与播放会使用同一时钟。M1 不使用模拟字幕。")
                }.padding(LingoSpacing.s6)
            }
            if !cinema {
                Rectangle().fill(LingoColors.border).frame(width:1)
                VStack(alignment:.leading,spacing:LingoSpacing.s5) {
                    ChipBar(values:["字幕","笔记","词汇"],selection:$tab)
                    if tab == "字幕" { Toggle("英文字幕",isOn:$model.english).onChange(of:model.english) { _,v in model.savePreference("subtitle.en",String(v)) }; Toggle("中文字幕",isOn:$model.chinese).onChange(of:model.chinese) { _,v in model.savePreference("subtitle.zh",String(v)) } }
                    else { StatePanel(title:tab == "词汇" ? "点词后查看完整词条" : "暂无笔记",detail:tab == "词汇" ? "词典释义、语境解释和原句将在这里同源呈现。" : "时间码笔记将在播放里程碑接入。") }
                    Spacer()
                }.padding(LingoSpacing.s4).frame(width:LingoLayout.inspectorWidth)
            }
        }
    }
}
struct DictionaryCheckView: View {
    @EnvironmentObject var model: AppModel
    @State private var query=""
    @State private var definition: WordDefinition?
    @State private var status="输入词条检查本地词典"
    var body: some View {
        VStack(alignment:.leading,spacing:LingoSpacing.s3) {
            Text("本地词典检查").font(LingoTypography.sectionTitle)
            HStack { TextField("ran / figure out",text:$query).textFieldStyle(.roundedBorder).onSubmit(lookup); Button("查词",action:lookup).buttonStyle(LingoButtonStyle()) }
            ScrollView {
                VStack(alignment:.leading,spacing:LingoSpacing.s3) {
                    if let word=definition {
                        Text(word.word).font(LingoTypography.popoverWord)
                        Text(word.phonetic).font(LingoTypography.supporting)
                        Text(word.partOfSpeech.isEmpty ? "词性未提供" : word.partOfSpeech).font(LingoTypography.caption).foregroundStyle(LingoColors.brandText)
                        Text(word.chinese.isEmpty ? "暂无中文释义" : word.chinese)
                        Text(word.english.isEmpty ? "暂无英文释义" : word.english).foregroundStyle(LingoColors.textSecondary)
                        Divider()
                        Text("DeepSeek 语境解释").font(LingoTypography.cardTitle)
                        Text("尚未选择字幕原句，无法请求语境解释。").foregroundStyle(LingoColors.textSecondary)
                    } else { Text(status).foregroundStyle(LingoColors.textSecondary) }
                }.frame(maxWidth:.infinity,alignment:.leading)
            }
            MilestoneNotice(text:"M1 词典检查；锚定弹窗、发音和收藏在查词里程碑接入。")
        }.padding(LingoLayout.popoverPadding).frame(maxHeight:LingoLayout.wordPopoverMaxHeight).background(LingoColors.surface).clipShape(RoundedRectangle(cornerRadius:LingoRadius.window)).overlay(RoundedRectangle(cornerRadius:LingoRadius.window).stroke(LingoColors.border,lineWidth:1))
    }
    private func lookup() {
        do { guard let dictionary=model.dictionary else { status="词典未安装，请运行词典构建流程。"; return }; definition=try dictionary.lookup(query); status=definition == nil ? "暂无完整释义，请检查拼写后重试。" : "" }
        catch { definition=nil; status=error.localizedDescription }
    }
}
struct AudioSkeletonView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        HStack(spacing:0) {
            VStack(spacing:LingoSpacing.s6) {
                RoundedRectangle(cornerRadius:LingoRadius.card).fill(LingoColors.brandSoft).frame(width:LingoLayout.podcastArtworkSize,height:LingoLayout.podcastArtworkSize).overlay(Image(systemName:"headphones").font(.system(size:56)).foregroundStyle(LingoColors.brand))
                Text(model.selectedMedia?.title ?? "尚未选择音频").font(LingoTypography.pageTitle)
                Text("无收听记录").foregroundStyle(LingoColors.textSecondary)
                Text("00:00 / --:--").monospacedDigit()
                MilestoneNotice(text:"共用播放、字幕与查词服务；M1 仅布局骨架。")
            }.padding(LingoSpacing.s8).frame(maxWidth:.infinity,maxHeight:.infinity).background(LingoColors.surfaceSubtle)
            VStack(alignment:.leading,spacing:LingoSpacing.s6) { Text("逐句字幕 Transcript").font(LingoTypography.sectionTitle); StatePanel(title:"暂无字幕",detail:"真实音频接入后显示同步转写稿。"); Spacer() }.padding(LingoSpacing.s6).frame(maxWidth:.infinity,maxHeight:.infinity)
        }
    }
}
struct VocabularySkeletonView: View {
    @EnvironmentObject var model: AppModel
    @State private var filter="全部"
    @State private var query=""
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:LingoSpacing.s6) {
                PageHeading(title:"词汇本 Vocabulary",subtitle:"每个单词，都来自一段真实的故事。")
                HStack { ChipBar(values:["全部","待复习","星标"],selection:$filter); Spacer(); LingoSearchField(prompt:"搜索词条或释义…",text:$query).frame(width:260) }
                HStack(alignment:.top,spacing:LingoSpacing.s5) {
                    VStack(spacing:0) {
                        HStack { Text("Word"); Spacer(); Text("Meaning"); Spacer(); Text("Source"); Spacer(); Text("Added"); Image(systemName:"star") }.font(LingoTypography.supporting).foregroundStyle(LingoColors.textSecondary).padding(LingoSpacing.s4).background(LingoColors.surfaceSubtle)
                        StatePanel(title:"还没有收藏的词汇",detail:"收藏和手动添加将在词汇里程碑接入。")
                    }.frame(maxWidth:.infinity)
                    VStack(spacing:LingoSpacing.s4) {
                        SurfaceCard { VStack(alignment:.leading,spacing:LingoSpacing.s4) { Text("今日复习").font(LingoTypography.sectionTitle); Text("\(model.due)").font(LingoTypography.pageTitle); Text("个单词待巩固").foregroundStyle(LingoColors.textSecondary); Button("查看复习") { model.route = .review }.buttonStyle(LingoButtonStyle()) }.frame(maxWidth:.infinity,alignment:.leading) }
                        StatePanel(title:"词条预览",detail:"选择一个词条，查看释义、原句与来源。")
                    }.frame(width:LingoLayout.vocabPreviewWidth)
                }
            }.padding(LingoSpacing.s8)
        }
    }
}
struct ReviewSkeletonView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(alignment:.leading,spacing:LingoSpacing.s8) {
            PageHeading(title:"今日复习",subtitle:"用间隔重复，让每个新学的表达真正留在记忆里。")
            VStack(spacing:LingoSpacing.s6) {
                HStack { Text("\(model.due) 个待复习"); Spacer(); Text("今日进度 0").foregroundStyle(LingoColors.textSecondary) }
                ProgressView(value:0).tint(LingoColors.brand)
                StatePanel(title:"今天没有待复习词汇",detail:"收藏真实词汇后，复习队列会根据到期时间生成。",actionTitle:"去学习",action:{ model.route = .library })
                MilestoneNotice(text:"M1 仅保留调度器接口；四档评分和排程在复习里程碑实现。")
            }.frame(maxWidth:550).frame(maxWidth:.infinity).padding(.top,LingoSpacing.s8)
            Spacer()
        }.padding(LingoSpacing.s8)
    }
}
