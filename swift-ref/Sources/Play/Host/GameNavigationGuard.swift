import UIKit
import WebKit

/// Answers everything the page could ask WebKit for beyond its own document, with no.
///
/// Alerts, confirms and prompts are not listed: without a delegate method WebKit shows
/// nothing, and the sandbox refuses them before that.
@MainActor
final class GameNavigationGuard: NSObject {
    /// The page is gone, or gave up its place by loading itself again.
    var onStop: () -> Void = {}
    private var isExpectingDocument = false
    private var documentURL: URL?

    /// One document may load, right after this.
    func expectDocument(at url: URL) {
        documentURL = url
        isExpectingDocument = true
    }

    private func isDocument(_ url: URL?) -> Bool { url != nil && url == documentURL }

    /// `#menu` links stay inside the page.
    private func isFragment(_ action: WKNavigationAction) -> Bool {
        guard action.navigationType != .reload, let url = action.request.url, url.fragment != nil,
              var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return false }
        parts.fragment = nil
        return isDocument(parts.url)
    }

    private func policy(for action: WKNavigationAction) -> WKNavigationActionPolicy {
        guard !action.shouldPerformDownload, let frame = action.targetFrame else { return .cancel }
        guard frame.isMainFrame else {
            // Frames made from the game's own data. They get the same sandbox and content rules.
            let url = action.request.url
            let isOwn = url?.scheme == "blob" || ["about:blank", "about:srcdoc"].contains(url?.absoluteString)
            return isOwn ? .allow : .cancel
        }
        if isExpectingDocument, isDocument(action.request.url) {
            isExpectingDocument = false
            return .allow
        }
        if isFragment(action) { return .allow }
        // The browser player ends a game that reloads itself. A link elsewhere is just refused.
        if isDocument(action.request.url) { onStop() }
        return .cancel
    }

    /// Refusing a navigation, or starting the next one, also ends in an error. The page that
    /// is there goes on.
    private func loadFailed(_ error: Error) {
        let error = error as NSError
        let isRefusal = error.domain == "WebKitErrorDomain" && error.code == 102
        let isCancelled = error.domain == NSURLErrorDomain && error.code == NSURLErrorCancelled
        if !isRefusal, !isCancelled { onStop() }
    }
}

/// The handler types are spelled like in the SDK. An almost right one still compiles, but then
/// WebKit never calls the method and allows what it was there to refuse.
extension GameNavigationGuard: WKNavigationDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
        decisionHandler(policy(for: navigationAction))
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
                 decisionHandler: @escaping @MainActor @Sendable (WKNavigationResponsePolicy) -> Void) {
        let url = navigationResponse.response.url
        // Blank pages and the game's own frames were let through above and carry no request.
        decisionHandler(isDocument(url) || ["about", "blob"].contains(url?.scheme) ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, didReceive challenge: URLAuthenticationChallenge,
                 completionHandler: @escaping @MainActor @Sendable (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        completionHandler(.cancelAuthenticationChallenge, nil)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        loadFailed(error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        loadFailed(error)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        onStop()
    }
}

extension GameNavigationGuard: WKUIDelegate {
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        nil
    }

    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType,
                 decisionHandler: @escaping @MainActor @Sendable (WKPermissionDecision) -> Void) {
        decisionHandler(.deny)
    }

    func webView(_ webView: WKWebView, requestDeviceOrientationAndMotionPermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo, decisionHandler: @escaping @MainActor @Sendable (WKPermissionDecision) -> Void) {
        decisionHandler(.deny)
    }
}

extension GameNavigationGuard {
    /// The photo and file picker. Earlier systems do not ask, so `relay.js` stops the tap there.
    @available(iOS 18.4, *)
    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters, initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping @MainActor @Sendable ([URL]?) -> Void) {
        completionHandler(nil)
    }
}

extension GameNavigationGuard: UIScrollViewDelegate {
    /// WebKit builds the pinch recognizer with the document, so it can only be stopped here.
    func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) {
        scrollView.pinchGestureRecognizer?.isEnabled = false
    }
}
