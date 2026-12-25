import UIKit

/// On a Mac the app is the iPad one in a window that can be resized; this keeps the window from
/// shrinking below the size the screens are laid out for.
@MainActor
enum MacWindow {
    static func keepUsable() {
        guard ProcessInfo.processInfo.isiOSAppOnMac else { return }
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            scene.sizeRestrictions?.minimumSize = CGSize(width: 390, height: 700)
        }
    }
}
