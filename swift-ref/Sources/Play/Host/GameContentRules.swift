import WebKit

/// Blocks every load that is not part of the page itself, below the reach of the game's
/// code. The document's own policy says the same; this holds when that has a gap.
@MainActor
enum GameContentRules {
    private static let identifier = "me.onvo.game.v1"

    static let source = #"""
    [
      {"trigger": {"url-filter": "^https?://"}, "action": {"type": "block"}},
      {"trigger": {"url-filter": "^wss?://"}, "action": {"type": "block"}},
      {"trigger": {"url-filter": "^file:"}, "action": {"type": "block"}},
      {"trigger": {"url-filter": "^https://game\\.invalid/$"}, "action": {"type": "ignore-previous-rules"}}
    ]
    """#

    /// Compiled once and kept by the system between launches. Nil means that no game may start.
    static func list() async -> WKContentRuleList? {
        guard let store = WKContentRuleListStore.default() else { return nil }
        if let known = try? await store.contentRuleList(forIdentifier: identifier) { return known }
        return try? await store.compileContentRuleList(forIdentifier: identifier, encodedContentRuleList: source)
    }
}
