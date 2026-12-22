import SwiftUI
import UIKit
import Observation

/// App-wide error/feedback presenter. Surfaces messages through the NATIVE
/// system alert (`UIAlertController`) — the platform's standard dialog for
/// errors — rather than a custom view.
///
/// One central API keeps call sites simple:
///   • Views:  `@Environment(ToastCenter.self) private var toasts` → `toasts.error(msg)`
///   • Models: `ToastCenter.shared.error(msg)`
///
/// Presenting via the top-most view controller means alerts appear correctly
/// even above sheets (composers, settings, etc.).
@MainActor @Observable
final class ToastCenter {
    /// Shared instance so `@Observable` models (which can't read `@Environment`)
    /// can present too. Views get this same instance via the environment.
    static let shared = ToastCenter()

    enum Style: Equatable { case error, success, info }

    // Show the actual message as the prominent line (no generic "Something went
    // wrong" banner over it) — e.g. a bad login reads "Wrong email or password".
    func error(_ message: String) { present(message, title: nil, style: .error) }
    func success(_ message: String) { present(message, title: nil, style: .success) }
    func info(_ message: String) { present(message, title: nil, style: .info) }

    func show(_ message: String, style: Style = .info) {
        switch style {
        case .error: error(message)
        case .success: success(message)
        case .info: info(message)
        }
    }

    private func present(_ message: String, title: String?, style: Style) {
        let body = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty, let top = Self.topViewController() else { return }
        // Never stack alerts on top of each other.
        if top is UIAlertController { return }

        let alert = UIAlertController(
            title: title ?? body,
            message: title == nil ? nil : body,
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: tr("common.done"), style: .default))
        UINotificationFeedbackGenerator().notificationOccurred(style == .error ? .error : .success)
        top.present(alert, animated: true)
    }

    /// The front-most presented view controller, so alerts surface above sheets.
    private static func topViewController(_ base: UIViewController? = nil) -> UIViewController? {
        let root = base ?? UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)?.rootViewController
        if let nav = root as? UINavigationController { return topViewController(nav.visibleViewController) }
        if let tab = root as? UITabBarController { return topViewController(tab.selectedViewController) }
        if let presented = root?.presentedViewController { return topViewController(presented) }
        return root
    }
}
