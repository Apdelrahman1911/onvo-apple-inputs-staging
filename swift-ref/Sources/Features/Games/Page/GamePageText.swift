import Foundation

/// The words of a game card, in the language of the app where the creator wrote one.
@MainActor
enum GamePageText {
    static var language: String { L.shared.locale.rawValue }

    static func title(_ game: Game) -> String { game.manifest.text(in: language).title }
    static func description(_ game: Game) -> String {
        game.manifest.text(in: language).description.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func creatorName(_ game: Game) -> String { game.creatorProfile.displayName ?? game.creator }

    /// "1–8 players", "2 players" or "Solo".
    static func players(_ game: Game) -> String {
        guard game.isMultiplayer else { return tr("games.card.solo") }
        let range = GameFormat.players(game.manifest)
        return game.minPlayers == game.capacity
            ? tr("games.card.players", count: game.capacity, ["range": range])
            : tr("games.card.players.other", ["range": range])
    }

    static func orientation(_ game: Game) -> String {
        switch game.player.orientation {
        case .any: tr("games.info.orientation.any")
        case .portrait: tr("games.info.orientation.portrait")
        case .landscape: tr("games.info.orientation.landscape")
        }
    }

    /// Each language by its own name. Codes the app has no name for stay out.
    static func languages(_ game: Game) -> String? {
        let names = game.languages.compactMap { code -> String? in
            switch code {
            case "en": tr("games.language.en")
            case "ar": tr("games.language.ar")
            default: nil
            }
        }
        guard !names.isEmpty else { return nil }
        return OnvoFormat.list(names.map { StringTable.isolated($0, language: language) })
    }

    static func screenshot(_ index: Int, of game: Game) -> String {
        title(game) + " · " + tr("games.page.screenshot", ["n": index + 1])
    }

    /// Who may play behind a private link.
    static func linkAccess(_ game: Game, isMember: Bool) -> String {
        guard game.allowsGuests else { return tr("games.link.signIn") }
        return tr(isMember ? "games.link.anyone" : "games.link.noAccount")
    }
}
