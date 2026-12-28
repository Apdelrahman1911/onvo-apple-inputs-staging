import SwiftUI
import WebKit

/// A web page that the server shows, for an event or an ad: as a modal or over the whole screen (`presentation`).
/// The server also chooses the header and when the close button comes: at once, after a countdown
/// (`show_close_after`), or when the page asks for it (`manual_close`).
///
/// Nobody stays locked in: the button also comes when the page breaks, and after `longestHold` in any case.
struct WebAdModal: View {
    let page: ServerPage
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var canClose: Bool
    @State private var remaining: Int
    /// The longest wait is over, or there is nothing to look at. The page has no say any more.
    @State private var isReleased = false

    private static let longestHold = 15

    private var modal: Status.WebModal { page.modal }
    private let countdown: Int
    private var isPageInCharge: Bool { modal.manualClose ?? false }

    init(page: ServerPage) {
        self.page = page
        countdown = min(max(page.modal.showCloseAfter ?? 0, 0), Self.longestHold)
        _canClose = State(initialValue: page.modal.manualClose != true && countdown == 0)
        _remaining = State(initialValue: countdown)
    }

    var body: some View {
        content
            .background(OnvoColor.sheet)
            .presentationBackground(OnvoColor.sheet)
            .presentationDragIndicator(canClose && !modal.fillsScreen ? .visible : .hidden)
            .interactiveDismissDisabled(!canClose)
            .task { await hold() }
            .onAppear {
                page.onAction = handle
                page.onLeave = { url in
                    dismiss()
                    openURL(url)
                }
                page.onFailure = release
            }
    }

    @ViewBuilder private var content: some View {
        let web = ServerPageView(page: page)
        if modal.showHeader ?? false {
            VStack(spacing: 0) {
                HStack(spacing: OnvoSpacing.sm) {
                    Text(verbatim: modal.title ?? "")
                        .onvoFont(.headline)
                        .foregroundStyle(OnvoColor.text)
                        .lineLimit(1)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    closing(.fill)
                }
                .padding(.horizontal, OnvoSpacing.md)
                .frame(minHeight: 56)
                web.ignoresSafeArea(edges: .bottom)
            }
        } else {
            web.ignoresSafeArea().overlay(alignment: .topTrailing) { closing(.clearGlass).padding(OnvoSpacing.sm) }
        }
    }

    @ViewBuilder private func closing(_ surface: IconButton.Surface) -> some View {
        if canClose {
            IconButton(.close, label: tr("common.close"), surface: surface) { dismiss() }
        } else if !isPageInCharge {
            Text(verbatim: "\(remaining)")
                .onvoFont(.meta)
                .monospacedDigit()
                .contentTransition(.numericText(countsDown: true))
                .foregroundStyle(surface == .fill ? OnvoColor.text : .white)
                .frame(width: 40, height: 40)
                .background(surface == .fill ? OnvoColor.fill : .black.opacity(0.4), in: Circle())
                .overlay {
                    Circle().trim(from: 0, to: 1 - Double(remaining) / Double(max(countdown, 1)))
                        .stroke(surface == .fill ? OnvoColor.text : .white, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: OnvoSize.touch, height: OnvoSize.touch)
                .onvoAnimation(OnvoMotion.control, value: remaining)
        }
    }

    private func hold() async {
        guard !canClose else { return }
        remaining = isPageInCharge ? Self.longestHold : countdown
        while remaining > 0 {
            try? await Task.sleep(for: .seconds(1))
            if Task.isCancelled { return }
            remaining -= 1
        }
        release()
    }

    private func release() {
        isReleased = true
        canClose = true
    }

    private func handle(_ action: String) {
        switch action {
        case "close": dismiss()
        case "showClose": canClose = true
        case "hideClose": canClose = isReleased
        default: break
        }
    }
}

private struct ServerPageView: UIViewRepresentable {
    let page: ServerPage

    func makeUIView(context: Context) -> WKWebView {
        page.view.isHidden = false
        return page.view
    }

    func updateUIView(_ view: WKWebView, context: Context) {}
}

/// The page itself. It is loaded before anybody sees it, so it opens finished or not at all.
///
/// It can call `window.onvo.close()`, `showClose()`, `hideClose()` and `open(address)`, and reads the language, the theme
/// and the version of the app from `window.onvo.app`. Links to ONVO open in the app, links to other sites leave it.
@MainActor
final class ServerPage: NSObject, Identifiable {
    let modal: Status.WebModal
    let view: WKWebView
    var onAction: (String) -> Void = { _ in }
    var onLeave: (URL) -> Void = { _ in }
    var onFailure: () -> Void = {}
    private var arrival: CheckedContinuation<Bool, Never>?

    nonisolated var id: ObjectIdentifier { ObjectIdentifier(self) }

    private init(_ modal: Status.WebModal, language: String, isDark: Bool) {
        self.modal = modal
        let configuration = WKWebViewConfiguration()
        // An announcement leaves nothing behind, so nobody can be recognized by the next one.
        configuration.websiteDataStore = .nonPersistent()
        configuration.allowsInlineMediaPlayback = true
        let app = ["platform": "ios", "version": APIClient.appVersion, "language": language, "theme": isDark ? "dark" : "light"]
        let facts = (try? JSONSerialization.data(withJSONObject: app)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        let actions = ["close", "showClose", "hideClose"].map {
            "\($0): function () { window.webkit.messageHandlers.onvo.postMessage({ action: '\($0)' }); }"
        }
        configuration.userContentController.addUserScript(WKUserScript(
            source: """
            window.onvo = { app: \(facts), \(actions.joined(separator: ", ")),
              open: function (address) { window.webkit.messageHandlers.onvo.postMessage({ action: 'open', address: String(address) }); } };
            """, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        view = WKWebView(frame: UIScreen.main.bounds, configuration: configuration)
        super.init()
        configuration.userContentController.add(WeakHandler(self), name: "onvo")
        view.navigationDelegate = self
        view.uiDelegate = self
        view.isOpaque = false
        view.backgroundColor = .clear
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.allowsLinkPreview = false
        #if DEBUG
        view.isInspectable = true
        #endif
    }

    /// - Returns: nil when the page does not arrive in time. It is tried again with the next visit.
    static func load(_ modal: Status.WebModal, language: String, isDark: Bool, within limit: Duration = .seconds(12)) async -> ServerPage? {
        guard let url = modal.address else { return nil }
        let page = ServerPage(modal, language: language, isDark: isDark)
        // Behind everything: a page outside of a window is loaded, but not drawn.
        page.view.isHidden = true
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.insertSubview(page.view, at: 0)
        var request = URLRequest(url: url, timeoutInterval: 12)
        request.setValue(language, forHTTPHeaderField: "Accept-Language")
        page.view.load(request)
        let timer = Task {
            try? await Task.sleep(for: limit)
            page.arrived(false)
        }
        let isThere = await withTaskCancellationHandler {
            await withCheckedContinuation { page.arrival = $0 }
        } onCancel: {
            Task { @MainActor in page.arrived(false) }
        }
        timer.cancel()
        page.view.removeFromSuperview()
        return isThere ? page : nil
    }

    private func arrived(_ isThere: Bool) {
        arrival?.resume(returning: isThere)
        arrival = nil
    }

    private func failed() {
        arrived(false)
        onFailure()
    }
}

extension ServerPage: WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        // Frames inside the page, such as an ad, have no say.
        guard message.frameInfo.isMainFrame, let body = message.body as? [String: Any], let action = body["action"] as? String else { return }
        guard action == "open" else { return onAction(action) }
        if let url = (body["address"] as? String).flatMap({ URL(string: $0, relativeTo: view.url)?.absoluteURL }) { onLeave(url) }
    }

    func webView(_ view: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = action.request.url else { return .cancel }
        let isTap = action.navigationType == .linkActivated, isWhole = action.targetFrame?.isMainFrame ?? true
        guard ServerPageLinks.leaves(url, from: modal.address, isTap: isTap, isWhole: isWhole, site: OnvoConfig.webBaseURL) else { return .allow }
        onLeave(url)
        return .cancel
    }

    /// `target="_blank"` has no window to open in.
    func webView(_ view: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = action.request.url { onLeave(url) }
        return nil
    }

    func webView(_ view: WKWebView, didFinish navigation: WKNavigation!) { arrived(true) }
    func webView(_ view: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) { failed() }
    func webView(_ view: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) { failed() }
    func webViewWebContentProcessDidTerminate(_ view: WKWebView) { failed() }

    func webView(_ view: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        // An error page of the server is nothing to interrupt somebody with.
        if response.isForMainFrame, let status = (response.response as? HTTPURLResponse)?.statusCode, status >= 400 { return .cancel }
        return .allow
    }
}

/// Which links of a page leave it.
enum ServerPageLinks {
    static func leaves(_ url: URL, from page: URL?, isTap: Bool, isWhole: Bool, site: URL) -> Bool {
        let scheme = url.scheme?.lowercased() ?? ""
        if ["about", "data", "blob"].contains(scheme) { return false }
        // The app itself, the App Store, a mail: nothing that a page could show.
        guard ["https", "http"].contains(scheme) else { return isWhole }
        guard isTap, isWhole else { return false }
        if let link = AppLink(url, site: site) {
            if case .page = link { return false }
            return true
        }
        return url.host()?.lowercased() != page?.host()?.lowercased()
    }
}

/// The configuration of a web view keeps its handler, and the page keeps the web view.
private final class WeakHandler: NSObject, WKScriptMessageHandler {
    private weak var target: (any WKScriptMessageHandler)?
    init(_ target: any WKScriptMessageHandler) { self.target = target }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(controller, didReceive: message)
    }
}
