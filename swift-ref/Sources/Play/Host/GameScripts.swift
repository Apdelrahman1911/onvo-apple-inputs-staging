import WebKit

/// The scripts that are in place before any code of the game runs.
@MainActor
enum GameScripts {
    /// The name the relay posts to. Only `world` can see it.
    static let handler = "onvo"
    static let world = WKContentWorld.world(name: "onvo-host")

    static let relay = WKUserScript(source: source("relay"), injectionTime: .atDocumentStart,
                                    forMainFrameOnly: true, in: world)
    /// Only in the opt-in host. No coordinates, key values or event payloads cross the bridge.
    static let activity = WKUserScript(source: """
        (() => {
          let last = -Infinity;
          function input(event) {
            if (!event.isTrusted || performance.now() - last < 1000) return;
            last = performance.now();
            webkit.messageHandlers.onvo.postMessage({ state: 'input' });
          }
          for (const type of ['pointerdown', 'pointermove', 'keydown'])
            addEventListener(type, input, { capture: true, passive: true });
        })();
        """, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: world)

    /// Notices when the game has something to show. The relay starts it.
    static let start = WKUserScript(source: source("start"), injectionTime: .atDocumentStart,
                                    forMainFrameOnly: true, in: world)
    /// In every frame, because an empty frame starts with fresh browser objects.
    static let page = WKUserScript(source: source("page"), injectionTime: .atDocumentStart,
                                   forMainFrameOnly: false, in: .page)
    /// Keeps the game going behind other apps while the player is in a room.
    static let awake = WKUserScript(source: source("awake"), injectionTime: .atDocumentStart,
                                    forMainFrameOnly: true, in: .page)

    private static func source(_ name: String) -> String {
        guard let url = Bundle(for: GameHost.self).url(forResource: name, withExtension: "js"),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            preconditionFailure("\(name).js is part of the app")
        }
        return text
    }
}
