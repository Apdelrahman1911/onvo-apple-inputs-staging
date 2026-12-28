import UIKit
import WebKit

/// A web view that behaves like a game surface instead of a document.
final class GameWebView: WKWebView {
    static func configuration(controller: WKUserContentController) -> WKWebViewConfiguration {
        let configuration = WKWebViewConfiguration()
        // Nothing survives the session, and no game shares anything with another one.
        configuration.websiteDataStore = .nonPersistent()
        configuration.userContentController = controller
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.allowsPictureInPictureMediaPlayback = false
        configuration.allowsAirPlayForMediaPlayback = false
        // The desktop mode of iPad reports a Mac with a mouse to the game.
        configuration.defaultWebpagePreferences.preferredContentMode = .mobile
        // The page has a made-up address. There is nothing to look up for it.
        configuration.preferences.isFraudulentWebsiteWarningEnabled = false
        return configuration
    }

    init(configuration: WKWebViewConfiguration) {
        super.init(frame: .zero, configuration: configuration)

        // The browser player's frame is transparent over black, too.
        isOpaque = false
        backgroundColor = .black
        underPageBackgroundColor = .black
        allowsLinkPreview = false
        allowsBackForwardNavigationGestures = false
        scrollView.backgroundColor = .black
        scrollView.contentInsetAdjustmentBehavior = .never
        // An HTML export may be taller than the screen, so it can scroll, but never pull.
        scrollView.bounces = false
        scrollView.bouncesZoom = false
        scrollView.scrollsToTop = false
        #if DEBUG
        isInspectable = true
        #endif
        removeDragging()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used in a storyboard") }

    /// Games receive the covered parts as numbers. The page's own `env(safe-area-inset-*)`
    /// is zero, as in the browser player, so nothing is counted twice.
    override var safeAreaInsets: UIEdgeInsets { .zero }

    /// The bar with arrows and Done above the keyboard has no use in a game.
    override var inputAccessoryView: UIView? { nil }

    /// A long press on a picture must stay a long press for the game.
    private func removeDragging() {
        for view in scrollView.subviews {
            for case let drag as UIDragInteraction in view.interactions { view.removeInteraction(drag) }
        }
    }
}
