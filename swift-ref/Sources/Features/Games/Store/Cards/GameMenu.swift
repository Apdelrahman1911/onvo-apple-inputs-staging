import SwiftUI

extension View {
    /// Long press on a game: play, save, share, its creator, and a report.
    func gameMenu(_ game: Game) -> some View { modifier(GameMenu(game: game)) }
}

private struct GameMenu: ViewModifier {
    let game: Game
    private var taps = GameTaps()

    init(game: Game) { self.game = game }

    func body(content: Content) -> some View {
        content.contextMenu { items } preview: { GameMenuPreview(game: game) }
    }

    @ViewBuilder
    private var items: some View {
        Button { taps.play(game) } label: { Label(taps.playTitle(game), onvo: .play, filled: true) }
        // The API keeps no shelf and takes no reports for a private link.
        if !game.isLink {
            let isSaved = taps.isSaved(game)
            Button { taps.toggleSaved(game) } label: {
                Label(tr(isSaved ? "games.unsave" : "games.save"), onvo: .bookmark, filled: isSaved)
            }
        }
        Button { taps.share(game) } label: { Label(tr("games.share"), onvo: .share) }
        Button { taps.openCreator(of: game) } label: {
            Label(tr("games.menu.creator", ["name": GamePageText.creatorName(game)]), onvo: .person)
        }
        if !taps.isOwn(game), !game.isLink {
            Divider()
            DangerButton(tr("games.report.game"), onvo: .flag) { taps.report(game) }
        }
    }
}

/// The whole picture of the game above its name. Previews are drawn without the environment of
/// the screen, so this uses the game alone.
private struct GameMenuPreview: View {
    let game: Game

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CoverImage(game.cover, title: GamePageText.title(game), radius: 0)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: GamePageText.title(game)).onvoFont(.headline).foregroundStyle(OnvoColor.text).lineLimit(2)
                MemberName(GamePageText.creatorName(game), badges: game.creatorProfile.badgeMarks, style: .meta).foregroundStyle(OnvoColor.textSecondary)
            }
            .padding(OnvoSpacing.lg)
        }
        .frame(width: 300, alignment: .leading)
        .background(OnvoColor.cardRaised)
    }
}
