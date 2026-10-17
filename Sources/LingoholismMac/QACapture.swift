#if LINGO_VISUAL_QA
import AppKit
import SwiftUI
import LingoCore

@main enum VisualQAMain {
    @MainActor static func main() {
        let application=NSApplication.shared
        application.setActivationPolicy(.regular)
        DispatchQueue.main.async { QACapture.start() }
        application.run()
    }
}
/// Screenshots use the real hosting window and an isolated empty user store; no Keychain reads.
@MainActor enum QACapture {
    static func start() {
        let root=URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let qaDirectory=URL(fileURLWithPath:NSTemporaryDirectory()).appendingPathComponent("LingoQA-\(UUID().uuidString)")
        let model=AppModel(dataDirectory:qaDirectory,dictionaryURL:Bundle.main.url(forResource:"ecdict",withExtension:"sqlite") ?? root.appendingPathComponent("DictionaryData/ecdict.sqlite"),lookup:(ProcessInfo.processInfo.arguments.contains("--lookup-states") || ProcessInfo.processInfo.arguments.contains("--hover-states") || ProcessInfo.processInfo.arguments.contains("--m5-pages")) ? WordLookupModel(loadSecrets:{ ServiceSecrets() }) : nil)
        let window=NSWindow(contentRect:NSRect(x:0,y:0,width:1360,height:840),styleMask:[.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView],backing:.buffered,defer:false)
        window.title="Lingoholism QA"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent=true
        window.isMovableByWindowBackground=true
        window.collectionBehavior.insert(.fullScreenPrimary)
        let hosting=NSHostingView(rootView:RootWindowView().environmentObject(model))
        hosting.sizingOptions=[]
        window.contentView=hosting
        window.center();window.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true)
        if !ProcessInfo.processInfo.arguments.contains("--interactive") && Bundle.main.bundleIdentifier != "com.slade2.lingoholism.hitqa" { Task {
            if ProcessInfo.processInfo.arguments.contains("--hover-states") { model.playback.freezeClockForPreview() }
            await prepareContent(model:model,qaDirectory:qaDirectory)
            if ProcessInfo.processInfo.arguments.contains("--refresh-r2") { await model.refreshContent() }
            if ProcessInfo.processInfo.arguments.contains("--player-check") { await playerCheck(model:model) }
            if ProcessInfo.processInfo.arguments.contains("--m5-regression") { await m5Regression(model:model) }
            await run(model:model,window:window)
        } }
    }
    static func prepareContent(model: AppModel,qaDirectory: URL) async {
            let args=ProcessInfo.processInfo.arguments
            if let i=args.firstIndex(of:"--source-dir"),args.indices.contains(i+1),let cache=model.contentCache {
                do {
                    let folder=URL(fileURLWithPath:args[i+1])
                    let urls=try FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil).sorted { $0.lastPathComponent<$1.lastPathComponent }
                    let video=urls.first { $0.pathExtension.lowercased() == "mp4" }
                    var audio: URL?
                    for candidate in urls where candidate.pathExtension.lowercased() == "mp3" {
                        let base=candidate.deletingPathExtension().path
                        let hasEnglish=FileManager.default.fileExists(atPath:base+".en.srt")
                        let hasChinese=FileManager.default.fileExists(atPath:base+".zh.srt")
                        if hasEnglish && hasChinese { audio=candidate;break }
                    }
                    for url in [video,audio].compactMap({ $0 }) {
                        let item=try await LocalContentImporter.inspect(url:url,folder:folder,cache:cache.directory)
                        try model.store?.saveLocal(item)
                    }
                    if let original=try model.store?.localContent().first,let bookmark=original.bookmark {
                        let source=try LocalContentImporter.resolve(bookmark)
                        try model.store?.removeLocal(id:original.id)
                        guard FileManager.default.fileExists(atPath:source.path) else { throw LingoError.message("Original unexpectedly missing") }
                        var relocated=try await LocalContentImporter.inspect(url:source,folder:folder,id:original.id,cache:cache.directory)
                        relocated.addedAt=original.addedAt;relocated.difficulty="中级";relocated.category="验收"
                        try model.store?.saveLocal(relocated)
                        print("REAL LOCAL MANAGEMENT CHECK: removal preserves original; relink keeps UUID; metadata saved")
                    }
                    try model.rebuildContent()
                    print("REAL LOCAL CHECK: count=\(model.mediaItems.count), video=\(model.mediaItems.filter { $0.kind == .video }.count), audio=\(model.mediaItems.filter { $0.kind == .audio }.count), bilingualAudio=\(model.mediaItems.filter { $0.kind == .audio && $0.englishKey != nil && $0.chineseKey != nil }.count), cover=\(model.mediaItems.filter { $0.coverPath != nil }.count)")
                } catch { print("REAL LOCAL CHECK failed (no sensitive details logged)") }
            }
            if args.contains("--app-cache"),let destination=model.contentCache {
                do {
                    let data: URL
                    if let i=args.firstIndex(of:"--app-cache-root"),args.indices.contains(i+1) { data=URL(fileURLWithPath:args[i+1]) }
                    else { data=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Containers/com.slade2.lingoholism.mac.v1/Data/Library/Application Support/com.slade2.Lingoholism.v1") }
                    let database=try SQLiteDatabase(url:data.appendingPathComponent("user.sqlite"),readOnly:true)
                    model.endpoint=try database.rows("SELECT value FROM settings WHERE key='r2.endpoint'").first?["value"] ?? ""
                    model.bucket=try database.rows("SELECT value FROM settings WHERE key='r2.bucket'").first?["value"] ?? "media"
                    let source=try IndexCache(directory:data.appendingPathComponent("ContentCache"))
                    if let cached=try source.load(identity:IndexCache.identity(model.configuration)) {
                        for file in try FileManager.default.contentsOfDirectory(at:source.directory,includingPropertiesForKeys:nil) where ["cache","json"].contains(file.pathExtension) {
                            let target=destination.directory.appendingPathComponent(file.lastPathComponent)
                            if !FileManager.default.fileExists(atPath:target.path) { try FileManager.default.copyItem(at:file,to:target) }
                        }
                        model.remoteIndex=cached.index;model.cachedIndex=true;model.lastSync=cached.fetchedAt.formatted(date:.abbreviated,time:.shortened)
                        model.r2Status="缓存索引 · 数据可能过期"
                        for row in try database.rows("SELECT media_id,duration_ms FROM playback_progress") {
                            if let id=row["media_id"],let duration=row["duration_ms"].flatMap(Int.init) { try model.store?.setDuration(mediaID:id,milliseconds:duration) }
                        }
                        // Authorized read-only snapshot into isolated QA storage. No keys copied; vocabulary/review rows remain in the isolated local QA store.
                        if args.contains("--real-library-snapshot") {
                            let target=try SQLiteDatabase(url:qaDirectory.appendingPathComponent("user.sqlite"))
                            for table in ["local_media","local_folders","playback_progress","playback_daily","vocabulary","review_events","ai_cache"] {
                                try target.execute("DELETE FROM "+table)
                                for row in try database.rows("SELECT * FROM "+table) {
                                    let columns=row.keys.sorted()
                                    let sql="INSERT INTO "+table+" ("+columns.joined(separator:",")+") VALUES ("+Array(repeating:"?",count:columns.count).joined(separator:",")+")"
                                    try target.execute(sql,columns.map { row[$0] })
                                }
                            }
                            model.stats=LearningStatistics(daily:try model.store!.dailySeconds())
                            model.refreshVocabulary()
                            model.selectedVocabularyID=model.vocabulary.first?.id
                        }
                        try model.rebuildContent()
                        let covers=model.mediaItems.filter { $0.source == .r2 && $0.coverPath != nil }.count
                        let durations=model.mediaItems.filter { $0.source == .r2 && $0.durationMs != nil }.count
                        var subtitleCount=0
                        for item in cached.index.items {
                            for key in [item.subtitleENKey,item.subtitleZHKey].compactMap({ $0 }) {
                                let file=source.resourceURL(identity:IndexCache.identity(model.configuration),id:item.id,key:key,updatedAt:cached.index.updatedAt)
                                if FileManager.default.fileExists(atPath:file.path) { subtitleCount+=1 }
                            }
                        }
                        print("REAL R2 CACHE CHECK: remote=\(cached.index.items.count), mixed=\(model.mediaItems.count), covers=\(covers), durations=\(durations), cachedSubtitles=\(subtitleCount)")
                    }
                } catch { print("REAL R2 CACHE CHECK failed (no sensitive details logged)") }
            }
            model.contentStarted=true
    }
    static func m5Regression(model: AppModel) async {
        if let video=model.mediaItems.first(where:{$0.source == .local && $0.kind == .video}) {
            let start=ProcessInfo.processInfo.systemUptime
            await model.playback.load(video,model:model);model.playback.play()
            try? await Task.sleep(for:.seconds(3));model.playback.pause()
            print("M5 LOCAL LARGE FILE: advancing=\(model.playback.clock.position>Double(video.positionMs)/1000+1), error=\(model.playback.error != nil), elapsed=\(String(format:"%.2f",ProcessInfo.processInfo.systemUptime-start))s")
        }
        if let index=model.remoteIndex,let cache=model.contentCache,let raw=index.items.first(where:{$0.type == .video}),let key=raw.subtitleENKey {
            do {
                let text=try String(contentsOf:cache.resourceURL(identity:IndexCache.identity(model.configuration),id:raw.id,key:key,updatedAt:index.updatedAt),encoding:.utf8)
                let start=ProcessInfo.processInfo.systemUptime,cues=SubtitleTimeline.merge(english:SRTParser.parse(text),chinese:[])
                for ms in stride(from:0,to:cues.last?.endMs ?? 0,by:200) { _=SubtitleTimeline.activeIndex(at:ms,in:cues) }
                print("M5 WHOLE EPISODE: cues=\(cues.count), parse+all200msLookups=\(String(format:"%.3f",ProcessInfo.processInfo.systemUptime-start))s")
                // Rapid real dictionary lookups in an isolated no-Key model; not a real AI service check.
                let local=WordLookupModel(loadSecrets:{ ServiceSecrets() })
                let start2=ProcessInfo.processInfo.systemUptime
                for cue in cues.prefix(20) { if let token=SubtitleTokenizer.tokens(cue.english).first(where:{$0.isWord}) { local.select(anchor:"regression",cue:cue,offset:token.id,model:model) } }
                try? await Task.sleep(for:.milliseconds(400));local.close(allowResume:false)
                print("M5 RAPID WORDS: 20 selections, finalLoading=\(local.loading), elapsed=\(String(format:"%.3f",ProcessInfo.processInfo.systemUptime-start2))s (isolated no-Key)")
            } catch { print("M5 WHOLE EPISODE: unavailable") }
        }
    }
    static func playerCheck(model: AppModel) async {
        let items=model.mediaItems.filter { !ProcessInfo.processInfo.arguments.contains("--r2-only") || $0.source == .r2 }
        for item in items {
            await model.playback.load(item,model:model,force:true)
            model.playback.play()
            try? await Task.sleep(for:.seconds(8))
            model.playback.pause()
            let clock=model.playback.clock
            print("PLAYER CHECK source=\(item.source.rawValue) type=\(item.kind.rawValue) advancing=\(clock.position>2) cues=\(model.playback.cues.count) error=\(model.playback.error != nil)")
            if clock.position>2 {
                let position=clock.position
                model.playback.seek(position+15)
                try? await Task.sleep(for:.seconds(1))
                let delta=clock.position-position
                print("PLAYER SEEK delta=\(String(format:"%.3f",delta)) within200ms=\(abs(delta-15)<0.2)")
                model.playback.saveNote("QA isolated note")
                if let note=model.playback.notes.first { model.playback.saveNote("Edited",id:note.id,timeMs:note.timeMs);model.playback.deleteNote(note) }
                print("PLAYER NOTES CRUD empty=\(model.playback.notes.isEmpty)")
            }
        }
        if ProcessInfo.processInfo.arguments.contains("--endurance"),let video=items.first(where:{ $0.source == .local && $0.kind == .video }) {
            await model.playback.load(video,model:model,force:true)
            let before=(try? model.store?.dailySeconds().values.reduce(0,+)) ?? 0
            model.playback.seek(0);model.playback.play()
            for minute in 1...10 { try? await Task.sleep(for:.seconds(60));print("PLAYER endurance minute=\(minute) position=\(Int(model.playback.clock.position))") }
            model.playback.pause()
            let after=(try? model.store?.dailySeconds().values.reduce(0,+)) ?? 0
            print("PLAYER TEN MINUTES recorded=\(Int(after-before))")
        }
    }
    static func run(model: AppModel,window: NSWindow) async {
        do {
            let arguments=ProcessInfo.processInfo.arguments
            let output: URL
            if let index=arguments.firstIndex(of:"--output"),arguments.indices.contains(index+1) { output=URL(fileURLWithPath:arguments[index+1]) }
            else { output=URL(fileURLWithPath:NSTemporaryDirectory()).appendingPathComponent("Lingoholism-M1-Captures",isDirectory:true) }
            try FileManager.default.createDirectory(at:output,withIntermediateDirectories:true)
            for size in [NSSize(width:1360,height:840),NSSize(width:1100,height:700)] {
                for (index,route) in (arguments.contains("--player-only") ? [Route.video,.audio] : (arguments.contains("--content-only") ? [Route.home,.library,.podcasts] : (arguments.contains("--header-only") ? [Route.home] : Route.allCases))).enumerated() {
                    if arguments.contains("--player-only") || arguments.contains("--m5-pages") { model.selectedMedia=model.mediaItems.first { $0.source == .local && $0.kind == (route == .audio ? .audio : .video) } }
                    if arguments.contains("--cached-video-preview"),[Route.video,.word].contains(route),let index=model.remoteIndex,let cache=model.contentCache,let raw=index.items.first(where:{$0.type == .video}),let item=model.mediaItems.first(where:{$0.id == model.remoteMediaID(raw.id)}),let enKey=raw.subtitleENKey {
                        let identity=IndexCache.identity(model.configuration)
                        let en=try String(contentsOf:cache.resourceURL(identity:identity,id:raw.id,key:enKey,updatedAt:index.updatedAt),encoding:.utf8)
                        let zh=try raw.subtitleZHKey.map { try String(contentsOf:cache.resourceURL(identity:identity,id:raw.id,key:$0,updatedAt:index.updatedAt),encoding:.utf8) } ?? ""
                        model.playback.freezeClockForPreview();model.playback.player.replaceCurrentItem(with:nil)
                        model.selectedMedia=item;model.playback.item=item
                        model.playback.clock.duration=Double(item.durationMs ?? 0)/1000;model.playback.clock.position=Double(item.positionMs)/1000;model.playback.clock.cueIndex=nil
                        model.playback.cues=SubtitleTimeline.merge(english:SRTParser.parse(en),chinese:SRTParser.parse(zh))
                        model.playback.chineseCues=SubtitleTimeline.merge(english:[],chinese:SRTParser.parse(zh))
                        model.playback.subtitleStatus="缓存字幕预览 · 未连接媒体（QA）"
                    }
                    model.route=route
                    window.setContentSize(size)
                    try await Task.sleep(for:.milliseconds(250))
                    guard let view=window.contentView else { throw CaptureError.missingView }
                    window.setContentSize(size);view.layoutSubtreeIfNeeded()
                    let prefix=String(format:"L-%02d-%@-%dx%d",index+1,route.rawValue,Int(size.width),Int(size.height))
                    try snapshot(arguments.contains("--header-only") ? (view.superview ?? view) : view,size:size,url:output.appendingPathComponent(prefix+".png"))
                    if arguments.contains("--subtitle-states"),let item=model.selectedMedia {
                        await model.playback.load(item,model:model)
                        model.playback.seek(42)
                        try await Task.sleep(for:.milliseconds(400))
                        model.playback.clock.cueIndex=SubtitleTimeline.activeIndex(at:Int(model.playback.clock.position*1000),in:model.playback.cues)
                        for (name,en,zh) in [("both",true,true),("english",true,false),("chinese",false,true),("neither",false,false)] {
                            model.english=en;model.chinese=zh
                            try await Task.sleep(for:.milliseconds(100))
                            view.layoutSubtreeIfNeeded()
                            try snapshot(view,size:size,url:output.appendingPathComponent(prefix+"-"+name+".png"))
                        }
                        model.english=true;model.chinese=true
                    }
                    if arguments.contains("--m5-pages"),route == .word,let word=model.vocabulary.first(where:{ word in !word.explanation.isEmpty && model.playback.cues.contains(where:{$0.english == word.sentenceEN}) }),let cue=model.playback.cues.first(where:{$0.english == word.sentenceEN}),let token=SubtitleTokenizer.tokens(cue.english).first(where:{ $0.isWord && ((try? model.dictionary?.lookup($0.text))?.word == word.lemma) }) {
                        model.playback.clock.position=Double(cue.startMs)/1000+0.1;model.playback.clock.cueIndex=model.playback.cues.firstIndex(where:{$0.id == cue.id})
                        model.lookup.select(anchor:"overlay:"+cue.id+":"+String(token.id),cue:cue,offset:token.id,model:model)
                        try await Task.sleep(for:.milliseconds(500));view.layoutSubtreeIfNeeded()
                        try snapshot(view,size:size,url:output.appendingPathComponent(prefix+"-dictionary.png"));model.lookup.close()
                    }
                    if arguments.contains("--m5-pages"),route == .review {
                        model.review.start(model:model,restart:true)
                        if model.review.current == nil {
                            // Isolated copy: use its actual saved words and reset only their copied due times.
                            let db=try SQLiteDatabase(url:model.contentCache!.directory.deletingLastPathComponent().appendingPathComponent("user.sqlite"))
                            try db.execute("UPDATE vocabulary SET due_at=?",[ISO8601DateFormatter().string(from:Date())]);model.refreshVocabulary();model.review.start(model:model,restart:true)
                        }
                        try await Task.sleep(for:.milliseconds(100));view.layoutSubtreeIfNeeded()
                        try snapshot(view,size:size,url:output.appendingPathComponent(prefix+"-question.png"))
                        model.review.revealed=true
                        try await Task.sleep(for:.milliseconds(100));view.layoutSubtreeIfNeeded()
                        try snapshot(view,size:size,url:output.appendingPathComponent(prefix+"-revealed.png"))
                        while model.review.current != nil { model.review.revealed=true;model.review.grade(.good,model:model);if model.review.error != nil { break } }
                        try await Task.sleep(for:.milliseconds(100));view.layoutSubtreeIfNeeded()
                        try snapshot(view,size:size,url:output.appendingPathComponent(prefix+"-complete.png"))
                    }
                    if arguments.contains("--lookup-states"),route == .audio,let item=model.selectedMedia {
                        await model.playback.load(item,model:model)
                        model.english=true;model.chinese=true
                        for target in ["it's","gonna"] {
                            guard let cue=model.playback.cues.first(where:{ SubtitleTokenizer.tokens($0.english).contains(where:{ $0.text.lowercased() == target }) }),let token=SubtitleTokenizer.tokens(cue.english).first(where:{$0.text.lowercased() == target}) else { continue }
                            model.playback.seek(Double(cue.startMs)/1000+0.1)
                            try await Task.sleep(for:.milliseconds(400))
                            model.playback.clock.cueIndex=model.playback.cues.firstIndex(where:{$0.id == cue.id})
                            model.lookup.select(anchor:"overlay:"+cue.id+":"+String(token.id),cue:cue,offset:token.id,model:model)
                            try await Task.sleep(for:.milliseconds(500))
                            view.layoutSubtreeIfNeeded()
                            try snapshot(view,size:size,url:output.appendingPathComponent(prefix+"-lookup-"+target.replacingOccurrences(of:"'",with:"")+".png"))
                            model.lookup.close()
                        }
                    }
                    if arguments.contains("--hover-states"),[Route.video,.audio].contains(route),let item=model.selectedMedia {
                        if route == .audio { await model.playback.load(item,model:model) }
                        model.english=true;model.chinese=true
                        let candidates=model.playback.cues
                        var target: (BilingualCue,SubtitleToken)?
                        for cue in candidates.prefix(100) {
                            for token in SubtitleTokenizer.tokens(cue.english).filter(\.isWord) {
                                if let match=try model.dictionary?.match(sentence:cue.english,offset:token.id),match.definition?.word.contains(" ") == true { target=(cue,token);break }
                            }
                            if target != nil { break }
                        }
                        if target == nil,let cue=candidates.first(where:{$0.english.lowercased().contains("it's")}),let token=SubtitleTokenizer.tokens(cue.english).first(where:{$0.text.lowercased() == "it's"}) { target=(cue,token) }
                        if let (cue,token)=target {
                            model.playback.clock.position=Double(cue.startMs)/1000+0.1
                            model.playback.clock.cueIndex=candidates.firstIndex(where:{$0.id == cue.id})
                            try await Task.sleep(for:.milliseconds(100))
                            model.lookup.hover(anchor:"overlay:"+cue.id+":"+String(token.id),cue:cue,offset:token.id,model:model)
                            for _ in 0..<200 {
                                if model.lookup.hoverPreview != nil { break }
                                try await Task.sleep(for:.milliseconds(10))
                            }
                            view.layoutSubtreeIfNeeded()
                            try snapshot(view,size:size,url:output.appendingPathComponent(prefix+"-hover.png"))
                            print("HOVER QA: \(route.rawValue), phrase=\(model.lookup.hoverPreview?.word ?? "not-found")")
                            model.lookup.hideHover()
                        }
                    }
                    if route == .home || route == .settings || route == .library,let scroll=findScroll(view),let document=scroll.documentView {
                        for fraction in route == .settings ? [0.5,1.0] : route == .library ? [0.4,1.0] : [0.35,0.65,1.0] {
                            let y=max(0,document.bounds.height-scroll.contentView.bounds.height)*fraction
                            scroll.contentView.scroll(to:NSPoint(x:0,y:y));scroll.reflectScrolledClipView(scroll.contentView)
                            try await Task.sleep(for:.milliseconds(100))
                            try snapshot(view,size:size,url:output.appendingPathComponent(prefix+(fraction == 1 ? "-bottom" : "-scroll-"+String(Int(fraction*100)))+".png"))
                        }
                    }
                }
            }
            print("QA captures: \(output.path)");NSApp.terminate(nil)
        } catch { fputs("QA capture failed: \(error)\n",stderr);exit(1) }
    }
    static func snapshot(_ view: NSView,size: NSSize,url: URL) throws {
        guard view.bounds.size == size else { throw CaptureError.wrongSize }
        guard let bitmap=view.bitmapImageRepForCachingDisplay(in:view.bounds) else { throw CaptureError.missingView }
        let target=(view.superview?.bounds.size == size ? view.superview : nil) ?? view
        target.cacheDisplay(in:target.bounds,to:bitmap)
        guard let data=bitmap.representation(using:.png,properties:[:]) else { throw CaptureError.missingView }
        if ProcessInfo.processInfo.arguments.contains("--capture-stream") {
            print("PNG:"+url.lastPathComponent+":"+data.base64EncodedString())
        } else { try data.write(to:url) }
    }
    static func findScroll(_ view: NSView) -> NSScrollView? {
        if let scroll=view as? NSScrollView { return scroll }
        for child in view.subviews { if let scroll=findScroll(child) { return scroll } }
        return nil
    }
    enum CaptureError: Error { case missingView,wrongSize }
}
#endif
