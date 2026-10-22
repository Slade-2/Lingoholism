import UIKit

@MainActor enum IOSOrientation {
    static var mask: UIInterfaceOrientationMask = .portrait
    static func landscape(_ enabled: Bool) {
        mask=enabled ? .landscape : .portrait
        guard let scene=UIApplication.shared.connectedScenes.compactMap({$0 as? UIWindowScene}).first(where:{$0.activationState == .foregroundActive}) else { return }
        scene.windows.first(where:{$0.isKeyWindow})?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        scene.requestGeometryUpdate(.iOS(interfaceOrientations:enabled ? .landscapeRight : .portrait))
    }
}
final class IOSAppDelegate: NSObject,UIApplicationDelegate {
    func application(_ application: UIApplication,supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask { IOSOrientation.mask }
}
