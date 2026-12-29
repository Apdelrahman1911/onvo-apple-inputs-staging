import SwiftUI

/// The Store's featured games as large posters. It moves only by hand.
struct FeaturedPager: View {
    let games: [Game]
    let layout: StoreLayout
    @State private var current: Game.ID?
    private var taps = GameTaps()

    init(games: [Game], layout: StoreLayout) {
        self.games = games
        self.layout = layout
    }

    private var index: Int { games.firstIndex { $0.id == current } ?? 0 }

    var body: some View {
        VStack(spacing: OnvoSpacing.md) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: StoreLayout.gutter) {
                    ForEach(games) { game in
                        FeaturedCard(game: game, isWide: layout.isWide).frame(width: layout.hero)
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, layout.margin, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
            .scrollPosition(id: $current)
            if games.count > 1 { dots }
        }
        .prefetchImages(games.map(\.cover), size: CGSize(width: layout.hero, height: layout.hero * 0.75))
        .modifier(FeaturedVoice(games: games, index: index) { current = games[$0].id })
    }

    private var dots: some View {
        HStack(spacing: 6) {
            ForEach(Array(games.enumerated()), id: \.element.id) { offset, _ in
                Capsule()
                    .fill(offset == index ? OnvoColor.text : OnvoColor.fillPressed)
                    .frame(width: offset == index ? 18 : 6, height: 6)
            }
        }
        .onvoAnimation(OnvoMotion.control, value: index)
        .accessibilityHidden(true)
    }
}

/// One adjustable element: swiping up and down turns the pages, and the actions belong to the
/// game that is shown.
private struct FeaturedVoice: ViewModifier {
    let games: [Game]
    let index: Int
    let show: (Int) -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        if games.indices.contains(index) {
            content
                .gameVoice(games[index], source: "featured/\(games[index].id)", prefix: tr("games.featured"))
                .accessibilityValue(tr("games.featured.position", ["index": index + 1, "count": games.count]))
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: if index + 1 < games.count { show(index + 1) }
                    case .decrement: if index > 0 { show(index - 1) }
                    @unknown default: break
                    }
                }
        } else {
            content
        }
    }
}

/// The whole breadth of the art stays sharp at the top. Below, it melts into a blurred copy
/// of itself, which carries the title and the buttons.
private struct FeaturedCard: View {
    let game: Game
    let isWide: Bool
    private var taps = GameTaps()
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(game: Game, isWide: Bool) {
        self.game = game
        self.isWide = isWide
    }

    private var source: String { "featured/\(game.id)" }

    var body: some View {
        ZStack(alignment: .bottom) {
            // The card grows beyond its shape when large text needs it.
            Color.clear.aspectRatio(isWide ? 16 / 9 : 4 / 5, contentMode: .fit)
            VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
                Spacer(minLength: isWide ? 80 : 150)
                words.allowsHitTesting(false)
                buttons
            }
            .padding(OnvoSpacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background {
            Button { taps.open(game, from: source) } label: { art }
                .buttonStyle(.plain)
        }
        .overlay(alignment: .top) { tags }
        .onvoCorners(OnvoRadius.card)
        .artEdge(OnvoRadius.card)
        .coverSource(source, radius: OnvoRadius.card)
        .playerOrigin(game.id)
        .contentShape(.contextMenuPreview, RoundedRectangle.onvo(OnvoRadius.card))
        .gameMenu(game)
        // White text and clear glass sit on dark art in both themes.
        .environment(\.colorScheme, .dark)
    }

    private var art: some View {
        ZStack(alignment: .top) {
            CoverBackdrop(game.cover, title: GamePageText.title(game))
            Color.clear
                .aspectRatio(isWide ? 16 / 9 : 4 / 3, contentMode: .fit)
                .overlay { picture }
                .mask {
                    LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: isWide ? 1 : 0.62),
                                           .init(color: isWide ? .black : .clear, location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                }
            VStack(spacing: 0) {
                OnvoGradient.artTop.frame(height: 84)
                Spacer(minLength: 0)
                OnvoGradient.artBottom.frame(height: 230)
            }
        }
        .contentShape(Rectangle())
    }

    /// A little wider than the card, so that it can lag behind while the pages move.
    private var picture: some View {
        let isStill = reduceMotion
        return RemoteImage(game.cover) { CoverPlaceholder(title: GamePageText.title(game), showsInitial: $0 == .missing) }
            .padding(.horizontal, isStill ? 0 : -18)
            .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                content.offset(x: isStill ? 0 : phase.value * -18)
            }
    }

    private var tags: some View {
        HStack {
            FactPill(nil, tr("games.featured"), surface: .onArt)
            Spacer()
            PlayersBadge(game: game)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(14)
        .allowsHitTesting(false)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
            Text(verbatim: GamePageText.title(game))
                .onvoFont(.display)
                .foregroundStyle(.white)
                .lineLimit(typeSize.isAccessibilitySize ? 3 : 2)
                .minimumScaleFactor(0.7)
                .shadow(color: .black.opacity(0.35), radius: 10)
            FlowLayout(spacing: 10, lineSpacing: 6) {
                MemberName(GamePageText.creatorName(game), badges: game.creatorProfile.badgeMarks, style: .callout)
                    .foregroundStyle(.white)
                GameScore(game: game, showsCount: true)
            }
        }
    }

    private var buttons: some View {
        let isSaved = taps.isSaved(game)
        return GlassContainer(spacing: 10) {
            FlowLayout(spacing: 10, lineSpacing: 10) {
                OnvoButton(taps.playTitle(game), icon: .play) { taps.play(game) }
                IconButton(.bookmark, label: tr(isSaved ? "games.unsave" : "games.save"), surface: .clearGlass, isOn: isSaved,
                           tint: OnvoColor.saveOnArt, size: 44) { taps.toggleSaved(game) }
                IconButton(.share, label: tr("games.share"), surface: .clearGlass, size: 44) { taps.share(game) }
            }
        }
    }
}
