import Foundation

/// Numbers that only games have.
enum GameFormat {
    /// "1–8", or "2" when the range is a single number.
    static func players(_ game: GameManifest) -> String {
        game.minPlayers == game.capacity ? "\(game.capacity)" : OnvoFormat.leftToRight("\(game.minPlayers)–\(game.capacity)")
    }
}
