import SwiftUI

/// A game in a list: its art, with the name, the score and how many can play on the art's own colors, and nothing
/// else. All of it opens the game. The maker, saving and sharing are in the menu of a long press.
///
/// - Parameter section: names the place, such as "store". The same game can be on screen more
///   than once, and the page has to grow out of the cover that was tapped.
struct GameCard: View {
    enum Size {
        /// Two next to each other, in grids and on most shelves.
        case small
        /// One at a time. It starts the game too.
        case large

        /// Width by height.
        var aspect: CGFloat { self == .small ? 1.02 : MeltingArt.wide }
        /// Where the art starts to melt, from the top.
        var melt: CGFloat { self == .small ? 0.34 : 0.42 }
    }

    let game: Game
    let section: String
    var size: Size
    /// Why it stands here, such as "Best match".
    var tag: String?
    private var taps = GameTaps()

    init(game: Game, section: String, size: Size = .small, tag: String? = nil) {
        self.game = game
        self.section = section
        self.size = size
        self.tag = tag
    }

    private var source: String { "\(section)/\(game.id)" }

    var body: some View {
        Button { taps.open(game, from: source) } label: { card }
            .buttonStyle(.pressable)
            // Next to the button and not inside it, so that each keeps its own touches.
            .overlay(alignment: .bottomTrailing) {
                if size == .large { play }
            }
            .contentShape(.contextMenuPreview, RoundedRectangle.onvo(OnvoRadius.xxl))
            .gameMenu(game)
            .gameVoice(game, source: source, prefix: tag)
    }

    @ViewBuilder
    private var card: some View {
        let card = GameArtCard(game.cover, title: GamePageText.title(game), aspect: size.aspect, isLarge: size == .large) {
            HStack(spacing: 5) {
                // "New" looks like the number of players next to it.
                if game.ratingCount > 0 { GameScore(game: game).fixedSize() } else { Text(tr("games.card.new")) }
                Text(verbatim: "·")
                Text(verbatim: GamePageText.players(game))
            }
            .padding(.trailing, size == .large ? 56 : 0)
        } top: {
            if let tag { FactPill(nil, tag, surface: .onArt) }
            Spacer(minLength: 0)
        }
        .coverSource(source, radius: OnvoRadius.xxl)
        // Only where the card can start the game does the player grow out of it.
        if size == .large { card.playerOrigin(game.id) } else { card }
    }

    private var play: some View {
        Button { taps.play(game) } label: {
            Icon(.play, filled: true, size: 20)
                .foregroundStyle(.black)
                .frame(width: 44, height: 44)
                .background(.white, in: Circle())
                .padding(OnvoSpacing.md)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle(scale: 0.88))
        .accessibilityHidden(true)
    }
}

/// As large as a card and empty. A lazy row does not know its height before its first card is
/// there, so it stands on one of these.
struct GameCardShape: View {
    var size = GameCard.Size.small

    var body: some View { Color.clear.aspectRatio(size.aspect, contentMode: .fit).accessibilityHidden(true) }
}

#if DEBUG
#Preview("Cards") {
    ScrollView {
        VStack(spacing: 24) {
            GameCard(game: GameSamples.games[0], section: "preview", size: .large)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                ForEach(GameSamples.games) { GameCard(game: $0, section: "preview") }
            }
        }
        .padding()
    }
    .gamePreviewSetting()
}
#endif
