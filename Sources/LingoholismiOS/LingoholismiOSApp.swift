import SwiftUI

@main struct LingoholismiOSApp: App {
    @UIApplicationDelegateAdaptor(IOSAppDelegate.self) private var appDelegate
    @StateObject private var model=Self.makeModel()
    // Simulator GUI tests supply an isolated on-disk fixture; production builds
    // cannot select this route, and no fixture or credentials ship in the App.
    private static var uiTestRoot: URL? {
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("--isolated-ui-tests"),let path=ProcessInfo.processInfo.environment["LINGO_UI_TEST_ROOT"],!path.isEmpty { return URL(fileURLWithPath:path) }
        #endif
        return nil
    }
    private static func makeModel() -> IOSAppModel {
        if let root=uiTestRoot { return IOSAppModel(dataDirectory:root.appendingPathComponent("User"),cacheDirectory:root.appendingPathComponent("Cache")) }
        // Hosted tests must never migrate or refresh the user's installed database.
        if NSClassFromString("XCTestCase") != nil {
            let root=FileManager.default.temporaryDirectory.appendingPathComponent("Lingoholism-Hosted-"+UUID().uuidString)
            return IOSAppModel(dataDirectory:root.appendingPathComponent("User"),cacheDirectory:root.appendingPathComponent("Cache"))
        }
        return IOSAppModel()
    }
    @Environment(\.scenePhase) private var scenePhase
    var body: some Scene {
        WindowGroup {
            IOSRootView().environmentObject(model)
                .environment(\.lingoTheme,.light)
                .preferredColorScheme(.light)
                .task { if Self.uiTestRoot == nil && NSClassFromString("XCTestCase") == nil { await model.start() } }
                .onChange(of:scenePhase) { _,phase in if phase == .background { model.background() } else if phase == .inactive { model.playback.flush() } else if phase == .active { model.snapshot();if model.startupComplete { Task { await model.syncNow() } } } }
        }
    }
}
