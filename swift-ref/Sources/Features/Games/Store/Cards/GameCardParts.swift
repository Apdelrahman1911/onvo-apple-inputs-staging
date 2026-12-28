import SwiftUI

/// The bookmark, with a small pop when it turns solid.
struct SaveIcon: View {
    let isSaved: Bool
    var size: CGFloat = 20
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isPopping = false

    var body: some View {
        Icon(.bookmark, filled: isSaved, size: size)
            .scaleEffect(isPopping ? 1.25 : 1)
            .animation(OnvoMotion.pop, value: isPopping)
            .onChange(of: isSaved) { _, isSaved in if isSaved && !reduceMotion { isPopping = true } }
            .task(id: isPopping) {
                guard isPopping else { return }
                try? await Task.sleep(for: .milliseconds(120))
                isPopping = false
            }
    }
}

/// How many can play, on a cover. Games for one person show nothing.
struct PlayersBadge: View {
    let game: Game

    var body: some View {
        if game.isMultiplayer { FactPill(.people, GameFormat.players(game.manifest), surface: .onArt) }
    }
}

/// The average with a star, or the word "New" for a game without votes.
struct GameScore: View {
    let game: Game
    var showsCount = false

    var body: some View {
        if let average = game.ratingAverage, game.ratingCount > 0 {
            RatingLabel(average, count: showsCount ? game.ratingCount : nil)
                .foregroundStyle(OnvoColor.text)
        } else {
            Text(tr("games.card.new")).onvoLabelFont(.meta).foregroundStyle(OnvoColor.textSecondary)
        }
    }
}

/// The face and name of the person behind a game.
struct GameCreatorLine: View {
    let game: Game
    var faceSize: CGFloat = 22

    var body: some View {
        HStack(spacing: 6) {
            Avatar(url: game.creatorProfile.avatarUrl, name: GamePageText.creatorName(game), size: faceSize)
            MemberName(GamePageText.creatorName(game), badges: game.creatorProfile.badgeMarks, style: .label, weight: .regular)
        }
        .foregroundStyle(OnvoColor.textSecondary)
    }
}

extension View {
    /// Reads a whole card as one element. What its small buttons do is in the actions.
    func gameVoice(_ game: Game, source: String?, prefix: String? = nil) -> some View {
        modifier(GameVoice(game: game, source: source, prefix: prefix))
    }
}

private struct GameVoice: ViewModifier {
    let game: Game
    let source: String?
    let prefix: String?
    private var taps = GameTaps()

    init(game: Game, source: String?, prefix: String?) {
        self.game = game
        self.source = source
        self.prefix = prefix
    }

    func body(content: Content) -> some View {
        content
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(words)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { taps.open(game, from: source) }
            .accessibilityAction(named: taps.playTitle(game)) { taps.play(game) }
            .accessibilityActions {
                if !game.isLink {
                    Button(tr(taps.isSaved(game) ? "games.unsave" : "games.save")) { taps.toggleSaved(game) }
                }
                Button(tr("games.share")) { taps.share(game) }
                Button(tr("games.menu.creator", ["name": GamePageText.creatorName(game)])) { taps.openCreator(of: game) }
            }
    }

    private var words: String {
        let score = game.ratingAverage.map { tr("games.card.rating", ["average": OnvoFormat.average($0)]) } ?? tr("games.card.new")
        return ([prefix, GamePageText.title(game), tr("games.card.by", ["name": GamePageText.creatorName(game)]), score,
                 GamePageText.players(game)].compactMap { $0 }).joined(separator: ", ")
    }
}
