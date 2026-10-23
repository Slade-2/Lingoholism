import SwiftUI
import AppKit

@main @MainActor enum LingoholismMain {
    static func main() {
        let args=ProcessInfo.processInfo.arguments
        if args.contains("--keychain-audit") {
            MacKeychainStore.diagnostic(direct:args.contains("--legacy-direct"));return
        }
        LingoholismApp.main()
    }
}
struct LingoholismApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var model=AppModel()
    var body: some Scene {
        WindowGroup("Lingoholism",id:"main") {
            RootWindowView().environmentObject(model)
                .frame(minWidth:LingoLayout.minWidth,minHeight:LingoLayout.minHeight)
                .background(WindowSetup())

        }.defaultSize(width:LingoLayout.referenceWidth,height:LingoLayout.referenceHeight)
            .windowStyle(.hiddenTitleBar)
            .windowResizability(.contentMinSize)
            .commands { CommandGroup(replacing:.newItem) {} }
    }
}
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.activate(ignoringOtherApps:true)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
struct WindowSetup: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view=NSView()
        DispatchQueue.main.async {
            view.window?.titlebarAppearsTransparent=true
            view.window?.titleVisibility = .hidden
            view.window?.title = "Lingoholism"
            view.window?.isMovableByWindowBackground = true
            view.window?.contentMinSize=NSSize(width:LingoLayout.minWidth,height:LingoLayout.minHeight)
        }
        return view
    }
    func updateNSView(_ nsView: NSView,context: Context) {}
}
