import SwiftUI

/// A game that somebody has pinned, with what they say about it. It is as low as "What's on your mind?". The art comes in
/// from the edge and melts through its own colors into the card.
struct PinnedGameCard: View {
    let game: Game
    var note: String?
    /// The cards of a row leave more of their width to the words.
    var isNarrow = false
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router

    private let button: CGFloat = 38
    private var art: CGFloat { isNarrow ? 86 : 128 }

    var body: some View {
        let source = "pinned/\(game.id)"
        Button { router.open(.game(GameTarget(game, source: source))) } label: {
            words
                .padding(.leading, art - 6)
                .padding(.trailing, button + 16)
                .padding(.vertical, 6)
                .frame(minHeight: OnvoSize.touch + 12)
                .background(alignment: .leading) { picture }
                .cardSurface()
                .onvoCorners(OnvoRadius.card)
                .contentShape(RoundedRectangle.onvo(OnvoRadius.card))
                .coverSource(source, radius: OnvoRadius.card)
        }
        .buttonStyle(.pressable)
        .accessibilityElement(children: .combine)
        .overlay(alignment: .trailing) { play.padding(.trailing, 6) }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(verbatim: GamePageText.title(game))
                .onvoLabelFont(.callout, weight: .semibold)
                .foregroundStyle(OnvoColor.text)
                .lineLimit(1, large: 2)
            HStack(spacing: 4) {
                Icon(.pin, filled: true, size: 12).accessibilityLabel(tr("profile.games.pinnedMark"))
                Text(verbatim: note ?? "\(tr("profile.games.pinnedMark")) · \(GamePageText.players(game))")
                    .lineLimit(1, large: 3)
                    .minimumScaleFactor(0.88)
            }
            .onvoLabelFont(.caption)
            .foregroundStyle(OnvoColor.textSecondary)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var picture: some View {
        ZStack(alignment: .leading) {
            // The colors reach further than the picture. Dark art would end in a gray edge on a light card without them.
            image(size: CGSize(width: 96, height: 96))
                .blur(radius: 16, opaque: true)
                .saturation(1.5)
                .frame(width: art + 48)
                .mask { fade(from: 0.3) }
                .opacity(0.6)
            image(size: nil).frame(width: art).clipped().mask { fade(from: 0.55) }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func image(size: CGSize?) -> some View {
        let title = GamePageText.title(game)
        return Color.clear
            .overlay { RemoteImage(game.cover, targetSize: size) { _ in CoverPlaceholder(title: title, showsInitial: false) } }
            .clipped()
    }

    /// Solid up to `start`, and gone at the end. The steps in between keep the edge soft.
    private func fade(from start: CGFloat) -> some View {
        let rest = 1 - start
        return LinearGradient(stops: [.init(color: .black, location: start), .init(color: .black.opacity(0.8), location: start + rest * 0.25),
                                      .init(color: .black.opacity(0.4), location: start + rest * 0.55),
                                      .init(color: .black.opacity(0.1), location: start + rest * 0.82), .init(color: .clear, location: 1)],
                              startPoint: .leading, endPoint: .trailing)
            .flipsForRightToLeftLayoutDirection(true)
    }

    private var play: some View {
        Button { GameStarter(game: game, app: app).start() } label: {
            Icon(.play, filled: true, size: 17)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(OnvoColor.text)
                .frame(width: button, height: button)
                .background(OnvoColor.fill, in: Circle())
                .frame(width: OnvoSize.touch, height: OnvoSize.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle(scale: 0.88))
        .accessibilityLabel(tr("games.play"))
    }
}
