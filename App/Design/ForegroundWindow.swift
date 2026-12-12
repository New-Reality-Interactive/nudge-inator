import UIKit

extension UIWindow {
    /// The key window of the scene in the foreground: the screen the person is looking at.
    @MainActor
    static var foregroundKey: UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }?
            .keyWindow
    }
}
