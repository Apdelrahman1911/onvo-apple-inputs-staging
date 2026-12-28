import SwiftUI

/// What somebody has pinned, first of all above their posts. On the own profile it takes the place of "What's on your mind?".
/// One game has the whole width. Several stand next to each other, at the same height, and end with the way to all games.
struct PinnedGames: View {
    /// The newest pin first.
    let games: [Game]
    let isSelf: Bool
    let showAll: () -> Void
    @Environment(GameChoices.self) private var choices
    @State private var editing: Game?

    var body: some View {
        Group {
            if games.count == 1 {
                card(games[0], isNarrow: false).padding(.horizontal, OnvoSpacing.feed)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: OnvoSpacing.sm) {
                        ForEach(games) { game in
                            // The next one looks in from the edge.
                            card(game, isNarrow: true).containerRelativeFrame(.horizontal) { width, _ in min(width * 0.86, 350) }
                        }
                        allGames
                    }
                    .scrollTargetLayout()
                }
                .contentMargins(.horizontal, OnvoSpacing.feed, for: .scrollContent)
                .scrollTargetBehavior(.viewAligned)
                .scrollClipDisabled()
            }
        }
        .onvoAnimation(OnvoMotion.layout, value: games.map(\.id))
        .sheet(item: $editing) { PinGameSheet(game: $0, pins: games) }
    }

    @ViewBuilder
    private func card(_ game: Game, isNarrow: Bool) -> some View {
        let card = PinnedGameCard(game: game, note: choices.pinNote(game), isNarrow: isNarrow)
        if isSelf {
            card.contextMenu {
                Button { editing = game } label: { Label(tr("profile.pin.edit"), onvo: .compose) }
                PinRemoval(game: game)
            }
        } else {
            card.gameMenu(game)
        }
    }

    private var allGames: some View {
        Button(action: showAll) {
            HStack(spacing: OnvoSpacing.sm) {
                Icon(.games, size: 22)
                Text(tr("rooms.filter.allGames")).onvoLabelFont(.callout, weight: .semibold).fixedSize()
            }
            .foregroundStyle(OnvoColor.text)
            .padding(.horizontal, OnvoSpacing.lg)
            .frame(maxHeight: .infinity)
            .frame(minHeight: OnvoSize.touch + 12)
            .cardSurface()
            .contentShape(RoundedRectangle.onvo(OnvoRadius.card))
        }
        .buttonStyle(.pressable)
    }
}

/// "Unpin from profile" in a menu.
private struct PinRemoval: View {
    let game: Game
    @Environment(GameChoices.self) private var choices
    @Environment(Relationships.self) private var people
    @Environment(AppModel.self) private var app

    var body: some View {
        Button {
            Task {
                if await choices.setPinned(false, game: game) == nil {
                    app.toasts.success(tr("profile.games.unpinnedToast"))
                    people.ownProfileChanged()
                } else {
                    app.toasts.error(tr("games.owner.pin.failed"))
                }
            }
        } label: {
            Label(tr("profile.games.unpin"), onvo: .pin)
        }
    }
}
