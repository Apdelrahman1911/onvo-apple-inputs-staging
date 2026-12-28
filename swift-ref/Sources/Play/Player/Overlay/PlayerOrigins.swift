import SwiftUI

/// Where the player grows from and shrinks back to: the cover of the game, or the bar.
/// Frames are in global coordinates. Nothing observes them, because they change while scrolling.
final class PlayerOrigins {
    /// One place on the screen that shows a cover. The same game can stand in several.
    final class Token {
        fileprivate(set) var frame: CGRect?
        /// Larger was reported later.
        fileprivate var turn = 0
    }

    private var covers: [Game.ID: [ObjectIdentifier: Token]] = [:]
    private var turn = 0
    /// The cover inside the now-playing bar, as it was last seen. The bar only appears
    /// together with the animation into it, so the first time there is an estimate.
    private var bar: CGRect?

    func setBar(_ frame: CGRect) { bar = frame }

    func barCover(on screen: CGSize, bottomInset: CGFloat, rightToLeft: Bool) -> CGRect {
        // The screen may have been turned since.
        if let bar, CGRect(origin: .zero, size: screen).contains(bar) { return bar }
        let side: CGFloat = 36
        let margin: CGFloat = 24
        let tabBar: CGFloat = 49
        return CGRect(x: rightToLeft ? screen.width - margin - side : margin,
                      y: screen.height - bottomInset - tabBar - side - 16, width: side, height: side)
    }

    func setCover(_ frame: CGRect, for game: Game.ID, from token: Token) {
        turn += 1
        token.frame = frame
        token.turn = turn
        covers[game, default: [:]][ObjectIdentifier(token)] = token
    }

    /// Takes back only what this place reported. The game may still stand elsewhere.
    func removeCover(of game: Game.ID, from token: Token) {
        covers[game]?[ObjectIdentifier(token)] = nil
        if covers[game]?.isEmpty == true { covers[game] = nil }
    }

    /// The cover of a game that is really on the screen. With several it is the one that
    /// appeared or moved last, which is the one the player just looked at.
    func cover(of game: Game.ID, on screen: CGSize) -> CGRect? {
        let visible = CGRect(origin: .zero, size: screen)
        return covers[game]?.values
            .filter { token in token.frame.map { $0.width > 8 && $0.height > 8 && visible.intersects($0) } == true }
            .max { $0.turn < $1.turn }?.frame
    }
}

private struct PlayerOriginsKey: EnvironmentKey {
    static let defaultValue = PlayerOrigins()
}

extension EnvironmentValues {
    var playerOrigins: PlayerOrigins {
        get { self[PlayerOriginsKey.self] }
        set { self[PlayerOriginsKey.self] = newValue }
    }
}

extension View {
    /// The player of this game opens out of this cover and closes back into it.
    func playerOrigin(_ game: Game.ID) -> some View {
        modifier(PlayerOriginModifier(game: game))
    }
}

private struct PlayerOriginModifier: ViewModifier {
    let game: Game.ID
    @State private var token = PlayerOrigins.Token()
    @Environment(\.playerOrigins) private var origins

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                origins.setCover($0, for: game, from: token)
            }
            // Coming back from another tab the place is the same, so no change reports it.
            .onAppear { if let frame = token.frame { origins.setCover(frame, for: game, from: token) } }
            .onDisappear { origins.removeCover(of: game, from: token) }
            .onChange(of: game) { old, new in
                origins.removeCover(of: old, from: token)
                if let frame = token.frame { origins.setCover(frame, for: new, from: token) }
            }
    }
}
