import SwiftUI

/// Starts a game the way this viewer may: at once, after signing in, or back into it.
@MainActor
struct GameStarter {
    let game: Game
    let app: AppModel

    private var isMinimized: Bool { app.play.stage == .minimized && app.play.session?.game.id == game.id }
    /// A Store game lets a guest in only through a room, which the player offers.
    private var mayPlay: Bool { app.isMember || game.allowsGuests }

    var title: String {
        if isMinimized { return tr("player.bar.back") }
        return tr(mayPlay ? "games.play" : "games.play.signIn")
    }

    func start() {
        let play = app.play
        guard !mayPlay else { return play.play(game) }
        app.router.asMember(.general) { [game] in play.play(game) }
    }
}

/// What to do with a game: play it, play it with others, make something of it. For its creator
/// the last one is managing it.
struct GameActions: View {
    let game: Game
    let model: GamePageModel
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let starter = GameStarter(game: game, app: app)
        VStack(spacing: OnvoSpacing.md) {
            OnvoButton(starter.title, icon: .play, size: .large, fullWidth: true, action: starter.start)
            if game.isMultiplayer || canRemix { pair {
                if game.isMultiplayer {
                    OnvoButton(tr("games.playTogether"), icon: .people, kind: .onGlow, fullWidth: true) {
                        router.asMember(.host) { [router, game] in router.present(.createRoom(GameTarget(game))) }
                    }
                }
                if canRemix {
                    OnvoButton(tr("games.remix"), icon: .shuffle, kind: .onGlow, fullWidth: true) { remix(game, router) }
                }
            } }
            if model.isCreator, !game.isLink { owner }
        }
    }

    /// Everybody sees it. Without the Creator plan the tap leads to the upgrade (`RemixSheet`).
    private var canRemix: Bool { !game.isLink && !model.isCreator }

    private var owner: some View {
        pair {
            OnvoButton(tr("games.owner.manage"), icon: .settings, kind: .onGlow, fullWidth: true) {
                router.open(AppLink.project(game.id, nil))
            }
            OnvoButton(tr(model.isPinned ? "games.owner.unpin" : "games.owner.pin"), icon: .pin, kind: .onGlow, fullWidth: true) {
                Haptics.play(.tap)
                if model.isPinned { model.togglePin() } else { router.present(.pinGame(game)) }
            }
        }
    }

    /// Next to each other, or below each other where the words need the width.
    private func pair(@ViewBuilder _ buttons: () -> some View) -> some View {
        let layout = typeSize >= .xxLarge
            ? AnyLayout(VStackLayout(spacing: OnvoSpacing.md)) : AnyLayout(HStackLayout(spacing: OnvoSpacing.md))
        return layout { buttons() }
    }
}

@MainActor
func remix(_ game: Game, _ router: AppRouter) {
    router.asMember(.build) { router.present(.remix(GameTarget(game))) }
}

/// The way to play once the large button has scrolled away.
struct GamePlayBar: View {
    let game: Game
    @Environment(AppModel.self) private var app

    var body: some View {
        HStack(spacing: OnvoSpacing.md) {
            CoverImage(game.cover, title: game.title, ratio: .square, radius: 10).frame(width: 40)
            Text(verbatim: GamePageText.title(game))
                .onvoFont(.callout, weight: .semibold)
                .foregroundStyle(OnvoColor.text)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            OnvoButton(tr("games.play.short"), icon: .play, action: GameStarter(game: game, app: app).start)
                .fixedSize()
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.leading, 10)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        .glass(.regular, in: Capsule())
    }
}
