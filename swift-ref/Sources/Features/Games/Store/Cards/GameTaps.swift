import Accessibility
import SwiftUI

/// What a tap on a game does, wherever the game is drawn: open it, play it, save it, share it.
///
///     private var taps = GameTaps()  // `var`: SwiftUI fills it in before every update
///     Button { taps.open(game, from: source) } label: { … }
///
/// The state of the login is looked up at the moment of the tap. A guest who signs in for it
/// has a new one by then.
struct GameTaps: DynamicProperty {
    @Environment(AppModel.self) private var app

    @MainActor private var choices: GameChoices { app.session.games }

    @MainActor var isMember: Bool { app.isMember }

    @MainActor func isOwn(_ game: Game) -> Bool { app.status?.user.id == game.creatorProfile.id }

    // MARK: Going somewhere

    /// - Parameter source: the cover the page grows from, such as "featured/mosslight".
    @MainActor func open(_ game: Game, from source: String? = nil, focus: GameTarget.Focus? = nil) {
        app.router.open(.game(GameTarget(game, focus: focus, source: source)))
    }

    /// The profile of the maker in a sheet, over the games.
    @MainActor func openCreator(of game: Game) {
        let maker = game.creatorProfile
        let author = Author(id: maker.id, username: game.creator, displayName: maker.displayName, avatarUrl: maker.avatarUrl,
                            isVerified: maker.isVerified, membershipBadge: maker.membershipBadge, creatorBadge: maker.creatorBadge,
                            badges: maker.badges, isBusiness: maker.isBusiness, affiliation: maker.affiliation)
        app.router.present(.profile(ProfileTarget(handle: game.creator, author: author)))
    }

    @MainActor func playTitle(_ game: Game) -> String { GameStarter(game: game, app: app).title }
    @MainActor func play(_ game: Game) { GameStarter(game: game, app: app).start() }

    @MainActor func share(_ game: Game) { app.router.present(.shareGame(game, room: nil)) }
    @MainActor func report(_ game: Game) {
        app.router.asMember(.general) { [app] in app.router.present(.report(ReportTarget(kind: .game, id: game.id))) }
    }

    // MARK: Saving

    @MainActor func isSaved(_ game: Game) -> Bool { choices.isSaved(game) }

    @MainActor func toggleSaved(_ game: Game) { setSaved(!isSaved(game), game) }

    @MainActor func setSaved(_ value: Bool, _ game: Game) {
        app.router.asMember(.save) { [app] in
            Haptics.play(.tap)
            AccessibilityNotification.Announcement(tr(value ? "games.save.done" : "games.unsave.done")).post()
            Task {
                guard let error = await app.session.games.save(value, game: game) else { return }
                app.toasts.error(GameFailure.text(error, else: "games.save.failed"))
            }
        }
    }

    // MARK: Lists

    /// Without the games of blocked creators, and without games that are gone.
    @MainActor func shows(_ game: Game) -> Bool {
        // A block or unblock of this session wins over the list from the server.
        !choices.unavailable.contains(game.id)
            && !app.session.people.isBlocked(game.creatorProfile.id, loaded: choices.isBlocked(game))
    }
}

enum GameFailure {
    /// Why something could not be changed, in one line.
    /// - Parameter key: what to say when the reason is neither the connection nor the limit.
    @MainActor static func text(_ error: any Error, else key: String) -> String {
        switch (error as? APIError)?.httpStatus {
        case 0 where (error as? APIError)?.rawCode == "network_error": tr("games.offline.action")
        case 429: tr("toast.rateLimited")
        default: tr(key)
        }
    }
}
