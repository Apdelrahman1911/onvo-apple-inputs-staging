import SwiftUI

/// Name, maker and facts of a game, centered on the end of its art.
struct GameTitleBlock: View {
    let game: Game
    let model: GamePageModel
    let showRatings: () -> Void
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    private var taps = GameTaps()

    init(game: Game, model: GamePageModel, showRatings: @escaping () -> Void) {
        (self.game, self.model, self.showRatings) = (game, model, showRatings)
    }

    var body: some View {
        VStack(spacing: OnvoSpacing.lg) {
            VStack(spacing: 10) {
                status
                Text(verbatim: GamePageText.title(game))
                    .onvoFont(.display)
                    .foregroundStyle(OnvoColor.text)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .minimumScaleFactor(0.75)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                creator
            }
            StatStrip(items: facts, isProminent: true).onvoAnimation(value: game)
            if game.isLink {
                Hint(GamePageText.linkAccess(game, isMember: app.isMember), icon: game.allowsGuests ? .globe : .lock)
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Status

    /// What is special right now. The line stays, so the name does not jump when players come and go.
    private var status: some View {
        ZStack {
            if game.isLink {
                FactPill(.link, tr("games.link.label"), surface: .onArt)
            } else if let online = game.playersOnline, online > 0 {
                Text(tr("games.card.playing", ["count": OnvoFormat.compact(online)]))
                .onvoLabelFont(.caption, weight: .semibold)
                .contentTransition(.numericText(value: Double(online)))
                .foregroundStyle(OnvoColor.text)
                .padding(.horizontal, OnvoSpacing.md)
                .frame(minHeight: 28)
                .glass(in: Capsule())
                .transition(.opacity)
            }
        }
        .frame(minHeight: 28)
        .onvoAnimation(value: game.playersOnline)
    }

    // MARK: Creator

    private var creator: some View {
        Button { taps.openCreator(of: game) } label: {
            HStack(spacing: OnvoSpacing.sm) {
                Avatar(url: game.creatorProfile.avatarUrl, name: GamePageText.creatorName(game), size: 32)
                MemberName(GamePageText.creatorName(game), badges: game.creatorProfile.badgeMarks, style: .headline)
                    .foregroundStyle(OnvoColor.text)
                    .lineLimit(1)
            }
            .frame(minHeight: OnvoSize.touch)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.pressable)
    }

    // MARK: Facts

    private var facts: [StatStrip.Item] {
        var items: [StatStrip.Item] = []
        if let average = game.ratingAverage {
            items.append(.init(id: "rating", value: .text(RatingFormat.average(average), icon: .star, tint: OnvoColor.star),
                               label: tr("ui.rating.count", count: game.ratingCount),
                               spoken: tr("ui.rating.value", ["average": RatingFormat.average(average)]), action: showRatings))
        }
        if let plays = game.plays, plays > 0 {
            items.append(.init(id: "plays", value: .text(OnvoFormat.compact(plays)), label: tr("games.stat.plays"),
                               spoken: tr("games.card.plays", count: plays, ["count": OnvoFormat.compact(plays)])))
        }
        items.append(.init(id: "players", value: .text(game.isMultiplayer ? GameFormat.players(game.manifest) : "1"),
                           label: game.isMultiplayer ? tr("games.info.players") : tr("games.card.solo"),
                           spoken: GamePageText.players(game)))
        items.append(.init(id: "genre", value: .icon(.tag), label: tr(game.category.titleKey)) { [router, game] in
            router.open(.genre(game.category))
        })
        return items
    }
}
