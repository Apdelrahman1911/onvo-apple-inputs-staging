import SwiftUI

/// The games that have an open room now, as covers to choose from. "All rooms" comes first.
struct RoomGameSlider: View {
    let model: RoomsModel
    /// For a game that is not in the list yet.
    let find: () -> Void

    private static let art = CGSize(width: 124, height: 78)

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: OnvoSpacing.md) {
                tile(tr("rooms.all"), detail: total, isOn: !model.hasGameFilter, tap: { model.choose([]) }) { mosaic }
                ForEach(model.openGames) { open in
                    let isOn = model.games.contains { $0.id == open.id }
                    tile(PlayerText.title(of: open.game), detail: open.rooms > 0 ? tr("rooms.count", count: open.rooms) : nil, isOn: isOn,
                         tap: { model.choose(isOn && model.games.count == 1 ? [] : [open.game]) }) {
                        RemoteImage(open.game.cover) { CoverPlaceholder(title: open.game.title, showsInitial: $0 == .missing) }
                    }
                }
                if model.hasMore {
                    tile(tr("rooms.filter.game"), detail: nil, isOn: false, tap: find) {
                        OnvoColor.fill.overlay { Icon(.search, size: 24).foregroundStyle(OnvoColor.textSecondary) }
                    }
                }
            }
            .scrollTargetLayout()
        }
        .contentMargins(.horizontal, OnvoSpacing.page, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .scrollClipDisabled()
    }

    /// Once every game was looked through.
    private var total: String? {
        model.hasMore ? nil : tr("rooms.count", count: model.openGames.reduce(0) { $0 + $1.rooms })
    }

    private func tile(_ title: String, detail: String?, isOn: Bool, tap: @escaping () -> Void,
                      @ViewBuilder art: () -> some View) -> some View {
        Button {
            Haptics.play(.select)
            tap()
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                Color.clear
                    .frame(width: Self.art.width, height: Self.art.height)
                    .overlay { art() }
                    .onvoCorners(OnvoRadius.lg)
                    .artEdge(OnvoRadius.lg)
                    .overlay {
                        if isOn { RoundedRectangle.onvo(OnvoRadius.lg + 4).strokeBorder(OnvoColor.ring, lineWidth: 2).padding(-4) }
                    }
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: title).onvoFont(.meta, weight: .semibold).foregroundStyle(isOn ? OnvoColor.text : OnvoColor.textSecondary)
                    // Every tile has this line, because the first one sets the height of the row.
                    Text(verbatim: detail ?? " ").onvoFont(.caption).foregroundStyle(OnvoColor.textTertiary)
                }
                .lineLimit(1)
            }
            .frame(width: Self.art.width, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// The first four covers, because the rooms of all of them are meant.
    @ViewBuilder
    private var mosaic: some View {
        let games = model.openGames.prefix(4).map(\.game)
        if games.count == 4 {
            Grid(horizontalSpacing: 1.5, verticalSpacing: 1.5) {
                GridRow { small(games[0]); small(games[1]) }
                GridRow { small(games[2]); small(games[3]) }
            }
        } else {
            OnvoColor.fill.overlay { Icon(.games, size: 26).foregroundStyle(OnvoColor.textSecondary) }
        }
    }

    private func small(_ game: Game) -> some View {
        Color.clear.overlay { RemoteImage(game.cover) { _ in CoverPlaceholder(title: game.title, showsInitial: false) } }.clipped()
    }
}
