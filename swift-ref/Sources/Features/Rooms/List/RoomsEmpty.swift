import SwiftUI

/// Nobody has a room open. The page then helps to open the first one.
struct RoomsEmpty: View {
    /// What could be hosted: the filtered games, or the popular ones.
    let games: [Game]
    var isFiltered = false
    let host: (Game?) -> Void
    @Environment(AppModel.self) private var app

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.section) {
            if games.isEmpty { withoutGames } else { withGames }
        }
        .padding(.top, OnvoSpacing.lg)
    }

    @ViewBuilder
    private var withGames: some View {
        EmptyState(art: .rooms, title: tr("rooms.empty.title"), message: tr(isFiltered ? "rooms.game.empty" : "rooms.empty.body")) {
            OnvoButton(tr(app.isMember ? "rooms.create" : "rooms.signInToHost"), icon: .plus, size: .large) {
                host(isFiltered && games.count == 1 ? games.first : nil)
            }
        }
        if !isFiltered || games.count > 1 {
            VStack(alignment: .leading, spacing: OnvoSpacing.md) {
                SectionHeader(tr("rooms.empty.pick"))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: OnvoSpacing.md, alignment: .top)], spacing: OnvoSpacing.md) {
                    ForEach(games.prefix(6)) { game in HostGameTile(game: game) { host(game) } }
                }
            }
        }
        RoomSteps()
        if !isFiltered { HostFromLink() }
    }

    @ViewBuilder
    private var withoutGames: some View {
        EmptyState(art: .rooms, title: tr("rooms.empty.title"), message: tr("rooms.empty.noGames")) {
            OnvoButton(tr("rooms.empty.ideas"), icon: .sparkles, kind: .secondary) { app.router.open(AppLink.build) }
        }
        HostFromLink()
        RoomSteps()
    }
}

/// A game to open a room for, with one tap. It is the poster of a room, with a plus in place of the seats.
struct HostGameTile: View {
    let game: Game
    /// What a tap does, for VoiceOver.
    var hint = tr("rooms.create")
    /// Why this game can not be chosen.
    var barrier: SwitchBarrier?
    let action: () -> Void

    private var note: String {
        if let barrier { return tr("player.switch.\(barrier.rawValue)") }
        guard game.isMultiplayer else { return tr("games.card.solo") }
        return tr("games.card.players", count: game.capacity, ["range": GameFormat.players(game.manifest)])
    }

    var body: some View {
        Button(action: action) {
            ArtPoster(game, name: PlayerText.title(of: game), note: note) {
                Spacer(minLength: 0)
                if barrier == nil {
                    Icon(.plus, size: 17)
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .foregroundStyle(OnvoColor.onAction)
                        .frame(width: 32, height: 32)
                        .background(OnvoColor.action, in: Circle())
                }
            }
            // The art itself lets touches through, and people tap the picture.
            .contentShape(RoundedRectangle.onvo(OnvoRadius.xxl))
        }
        .buttonStyle(.pressable)
        .disabled(barrier != nil)
        .opacity(barrier == nil ? 1 : 0.42)
        .accessibilityElement(children: .combine)
        .accessibilityHint(hint)
    }
}

private struct RoomSteps: View {
    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
            Text(tr("rooms.how.title")).onvoFont(.headline).foregroundStyle(OnvoColor.text).accessibilityAddTraits(.isHeader)
            step(.games, "rooms.how.game")
            step(.hand, "rooms.how.approval")
            step(.share, "rooms.how.share")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(OnvoSpacing.lg)
        .cardSurface()
    }

    private func step(_ icon: OnvoIcon, _ key: String) -> some View {
        HStack(alignment: .top, spacing: OnvoSpacing.md) {
            Icon(icon, size: 21).foregroundStyle(OnvoColor.accent).accessibilityHidden(true)
            Text(tr(key)).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
#Preview("Empty") { ScrollView { RoomsEmpty(games: RoomSamples.games) { _ in }.padding() }.roomPreviewSetting() }
#Preview("No games") { ScrollView { RoomsEmpty(games: []) { _ in }.padding() }.roomPreviewSetting() }
#endif
