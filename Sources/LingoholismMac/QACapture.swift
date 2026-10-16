#if LINGO_VISUAL_QA
import AppKit
import SwiftUI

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
        let model=AppModel(dataDirectory:URL(fileURLWithPath:NSTemporaryDirectory()).appendingPathComponent("LingoQA-\(UUID().uuidString)"),dictionaryURL:root.appendingPathComponent("DictionaryData/ecdict.sqlite"))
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
        if !ProcessInfo.processInfo.arguments.contains("--interactive") && Bundle.main.bundleIdentifier != "com.slade2.lingoholism.hitqa" { Task { await run(model:model,window:window) } }
    }
    static func run(model: AppModel,window: NSWindow) async {
        do {
            let arguments=ProcessInfo.processInfo.arguments
            let output: URL
            if let index=arguments.firstIndex(of:"--output"),arguments.indices.contains(index+1) { output=URL(fileURLWithPath:arguments[index+1]) }
            else { output=URL(fileURLWithPath:NSTemporaryDirectory()).appendingPathComponent("Lingoholism-M1-Captures",isDirectory:true) }
            try FileManager.default.createDirectory(at:output,withIntermediateDirectories:true)
            for size in [NSSize(width:1360,height:840),NSSize(width:1100,height:700)] {
                for (index,route) in (arguments.contains("--header-only") ? [Route.home] : Route.allCases).enumerated() {
                    model.route=route
                    window.setContentSize(size)
                    try await Task.sleep(for:.milliseconds(250))
                    guard let view=window.contentView else { throw CaptureError.missingView }
                    window.setContentSize(size);view.layoutSubtreeIfNeeded()
                    let prefix=String(format:"L-%02d-%@-%dx%d",index+1,route.rawValue,Int(size.width),Int(size.height))
                    try snapshot(arguments.contains("--header-only") ? (view.superview ?? view) : view,size:size,url:output.appendingPathComponent(prefix+".png"))
                    if route == .home || route == .settings,let scroll=findScroll(view),let document=scroll.documentView {
                        for fraction in route == .settings ? [0.5,1.0] : [1.0] {
                            let y=max(0,document.bounds.height-scroll.contentView.bounds.height)*fraction
                            scroll.contentView.scroll(to:NSPoint(x:0,y:y));scroll.reflectScrolledClipView(scroll.contentView)
                            try await Task.sleep(for:.milliseconds(100))
                            try snapshot(view,size:size,url:output.appendingPathComponent(prefix+(fraction == 1 ? "-bottom" : "-middle")+".png"))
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
        view.cacheDisplay(in:view.bounds,to:bitmap)
        guard let data=bitmap.representation(using:.png,properties:[:]) else { throw CaptureError.missingView }
        try data.write(to:url)
    }
    static func findScroll(_ view: NSView) -> NSScrollView? {
        if let scroll=view as? NSScrollView { return scroll }
        for child in view.subviews { if let scroll=findScroll(child) { return scroll } }
        return nil
    }
    enum CaptureError: Error { case missingView,wrongSize }
}
#endif
