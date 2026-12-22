import SwiftUI
import UIKit
import WebKit

/// A chrome-less `WKWebView` for webview modals (manual ads). Exposes a tiny JS
/// bridge so the page itself can drive the modal:
///   window.onvo.close()      → dismiss the sheet
///   window.onvo.showClose()  → reveal the native close button
///   window.onvo.hideClose()  → hide it again
struct WebContentView: UIViewRepresentable {
    let url: URL
    var onAction: (String) -> Void = { _ in }

    func makeCoordinator() -> Coordinator { Coordinator(onAction: onAction) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        let controller = WKUserContentController()
        controller.add(context.coordinator, name: "onvo")
        let shim = """
        window.onvo = {
          close: function () { window.webkit.messageHandlers.onvo.postMessage({ action: 'close' }); },
          showClose: function () { window.webkit.messageHandlers.onvo.postMessage({ action: 'showClose' }); },
          hideClose: function () { window.webkit.messageHandlers.onvo.postMessage({ action: 'hideClose' }); }
        };
        """
        controller.addUserScript(WKUserScript(source: shim, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        config.userContentController = controller

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}

    // Break the WKScriptMessageHandler retain cycle when the sheet goes away.
    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.configuration.userContentController.removeAllScriptMessageHandlers()
    }

    final class Coordinator: NSObject, WKScriptMessageHandler {
        let onAction: (String) -> Void
        init(onAction: @escaping (String) -> Void) { self.onAction = onAction }
        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any], let action = body["action"] as? String else { return }
            onAction(action)
        }
    }
}

/// Webview modal (manual ads) as a clean, liquid-glass sheet. All chrome is
/// server-driven: an optional header, and a close button that's either immediate
/// (default), revealed after a circular countdown (`show_close_after`), or fully
/// owned by the page (`manual_close`, via `window.onvo`). Swipe-to-dismiss is
/// only enabled once closing is allowed.
struct WebAdModal: View {
    let modal: Status.WebModal
    @Environment(\.dismiss) private var dismiss

    @State private var closeAllowed: Bool
    @State private var remaining: Int

    private var total: Int { max(0, modal.showCloseAfter ?? 0) }
    private var manual: Bool { modal.manualClose ?? false }
    private var hasHeader: Bool { modal.showHeader ?? false }

    init(modal: Status.WebModal) {
        self.modal = modal
        let after = max(0, modal.showCloseAfter ?? 0)
        let manualClose = modal.manualClose ?? false
        // Default: closable right away. Manual or a countdown holds it shut first.
        _closeAllowed = State(initialValue: !manualClose && after == 0)
        _remaining = State(initialValue: after)
    }

    var body: some View {
        content
            .presentationBackground(.regularMaterial)   // liquid-glass sheet
            .presentationDragIndicator(closeAllowed ? .visible : .hidden)
            .interactiveDismissDisabled(!closeAllowed)
            .task { await runCountdown() }
    }

    @ViewBuilder private var content: some View {
        if let url = URL(string: modal.url) {
            if hasHeader {
                VStack(spacing: 0) {
                    header
                    WebContentView(url: url, onAction: handle).ignoresSafeArea(edges: .bottom)
                }
            } else {
                WebContentView(url: url, onAction: handle)
                    .ignoresSafeArea(edges: .bottom)
                    .overlay(alignment: .topTrailing) { closeControl.padding(OnvoSpacing.md) }
            }
        } else {
            Color.clear.onAppear { dismiss() }
        }
    }

    private var header: some View {
        HStack(spacing: OnvoSpacing.sm) {
            Text(modal.title ?? "").font(.subheadline.weight(.semibold)).lineLimit(1)
            Spacer(minLength: 0)
            closeControl
        }
        .padding(.horizontal, OnvoSpacing.md)
        .frame(height: 50)
        .background(.ultraThinMaterial)
    }

    @ViewBuilder private var closeControl: some View {
        if closeAllowed {
            // Native iOS dismiss glyph — the filled-circle X, large, white on a
            // translucent dark disc so it reads over any web content, with a
            // generous tap target.
            Button { dismiss() } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 34))
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .black.opacity(0.4))
                    .shadow(color: .black.opacity(0.25), radius: 4, y: 1)
                    .padding(6)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("stories.close"))
        } else if manual {
            // The page owns the close button until it calls window.onvo.showClose().
            EmptyView()
        } else {
            countdownRing
        }
    }

    /// Google-ads style: a ring that fills over `show_close_after` seconds with the
    /// remaining count in the middle; the user can't close until it completes.
    private var countdownRing: some View {
        let progress = total > 0 ? Double(total - remaining) / Double(total) : 1
        return ZStack {
            Circle().stroke(Color.white.opacity(0.3), lineWidth: 3)
            Circle().trim(from: 0, to: progress)
                .stroke(Color.white, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(remaining)").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
        }
        .frame(width: 38, height: 38)
        .padding(6)
        .background(.black.opacity(0.4), in: Circle())
        .shadow(color: .black.opacity(0.25), radius: 4, y: 1)
        .animation(.linear(duration: 0.25), value: remaining)
    }

    private func runCountdown() async {
        guard !manual, total > 0 else { return }
        while remaining > 0 {
            try? await Task.sleep(for: .seconds(1))
            remaining -= 1
        }
        closeAllowed = true
    }

    private func handle(_ action: String) {
        switch action {
        case "close": dismiss()
        case "showClose": closeAllowed = true
        case "hideClose": closeAllowed = false
        default: break
        }
    }
}
