import SwiftUI

@main struct LingoholismiOSApp: App {
    @UIApplicationDelegateAdaptor(IOSAppDelegate.self) private var appDelegate
    @StateObject private var model=Self.makeModel()
    private static func makeModel() -> IOSAppModel {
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
                .task { await model.start() }
                .onChange(of:scenePhase) { _,phase in if phase == .background { model.background() } else if phase == .inactive { model.playback.flush() } }
        }
    }
}
