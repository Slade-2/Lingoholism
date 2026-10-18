import SwiftUI

@main struct LingoholismiOSApp: App {
    @StateObject private var model=IOSAppModel()
    var body: some Scene {
        WindowGroup {
            IOSRootView().environmentObject(model)
                .environment(\.lingoTheme,.light)
                .preferredColorScheme(.light)
                .task { await model.start() }
        }
    }
}
