import SwiftUI
import UIKit

/// Owns the window that holds toasts. A window of its own is the only place that is above
/// sheets and full-screen covers, which SwiftUI presents above every overlay of the page.
@MainActor
final class ToastPresenter {
    private unowned let center: ToastCenter
    private var window: ToastWindow?
    private var hiding: Task<Void, Never>?

    init(center: ToastCenter) { self.center = center }

    func show() {
        hiding?.cancel()
        guard let scene = Self.activeScene else { return }
        let window = window(for: scene)
        // The app's theme choice lives on its own window, not on this one.
        window.overrideUserInterfaceStyle = Self.frontController(in: scene)?.traitCollection.userInterfaceStyle ?? .unspecified
        window.isHidden = false
    }

    /// Takes the window away once the message has slid out.
    func hide() {
        window?.touchArea = .null
        hiding?.cancel()
        hiding = Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.6))
            guard !Task.isCancelled else { return }
            self?.window?.isHidden = true
        }
    }

    private func window(for scene: UIWindowScene) -> ToastWindow {
        if let window, window.windowScene === scene { return window }
        self.window?.isHidden = true
        let window = ToastWindow(windowScene: scene)
        window.windowLevel = .statusBar
        window.backgroundColor = .clear
        let host = ToastController(rootView: ToastHost(center: center) { [weak window] frame in
            window?.touchArea = frame
        })
        host.view.backgroundColor = .clear
        window.rootViewController = host
        self.window = window
        return window
    }

    private static var activeScene: UIWindowScene? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first { $0.activationState == .foregroundActive }
            ?? scenes.first { $0.activationState == .foregroundInactive }
            ?? scenes.first
    }

    /// The controller the person is looking at, below the toast.
    fileprivate static func frontController(in scene: UIWindowScene?) -> UIViewController? {
        let windows = scene?.windows.filter { !($0 is ToastWindow) } ?? []
        var front = (windows.first(where: \.isKeyWindow) ?? windows.first)?.rootViewController
        while let next = front?.presentedViewController, !next.isBeingDismissed { front = next }
        return front
    }
}

/// Lets every touch through that is not on the message, and never takes the keyboard.
private final class ToastWindow: UIWindow {
    var touchArea: CGRect = .null

    override var canBecomeKey: Bool { false }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        touchArea.contains(point)
    }
}

/// The topmost window decides about the status bar and rotation. This one passes both
/// questions on to the screen below, so a toast changes neither.
private final class ToastController: UIHostingController<ToastHost> {
    private var front: UIViewController? { ToastPresenter.frontController(in: view.window?.windowScene) }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        guard let front else { return .default }
        return (front.childForStatusBarStyle ?? front).preferredStatusBarStyle
    }

    override var prefersStatusBarHidden: Bool {
        guard let front else { return false }
        return (front.childForStatusBarHidden ?? front).prefersStatusBarHidden
    }

    override var prefersHomeIndicatorAutoHidden: Bool {
        guard let front else { return false }
        return (front.childForHomeIndicatorAutoHidden ?? front).prefersHomeIndicatorAutoHidden
    }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        front?.supportedInterfaceOrientations ?? .allButUpsideDown
    }
}
