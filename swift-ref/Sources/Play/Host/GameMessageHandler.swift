import WebKit

/// Receives what the relay posts. The controller keeps its handlers alive, so this stands
/// between it and the host.
@MainActor
final class GameMessageHandler: NSObject, WKScriptMessageHandler {
    var onInput: (() -> Void)?
    var onConnect: () -> Void = {}
    /// The game has finished loading, as far as one can see.
    var onShown: () -> Void = {}
    /// The page's message as JSON text, and whether a touch came right before it.
    var onMessage: (String, Bool) -> Void = { _, _ in }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, let body = message.body as? [String: Any] else { return }
        if let text = body["text"] as? String {
            onMessage(text, body["gesture"] as? Bool == true)
        } else if let state = body["state"] as? String {
            switch state {
            case "input": onInput?()
            case "connected": onConnect()
            case "shown": onShown()
            default: break
            }
        }
    }
}
