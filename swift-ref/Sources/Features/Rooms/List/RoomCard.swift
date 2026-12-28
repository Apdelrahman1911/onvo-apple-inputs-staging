import SwiftUI

/// A public room in a list. A tap opens its preview; nothing joins from here.
///
///     RoomCard(room: item)                  // cover on top, for grids and rails
///     RoomCard(room: item, style: .row)     // the people in it at the side, without art
///     RoomCard(room: item, style: .poster)  // the art and the names on it, for rails
struct RoomCard: View {
    enum Style: String { case grid, row, poster }
    static let posterAspect = MeltingArt.tall

    let room: RoomItem
    var style = Style.grid
    /// Not where every room belongs to the same game.
    var showsGame = true

    @Environment(AppModel.self) private var model
    @Environment(PlayCenter.self) private var play
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.reportRoom) private var report

    private var isInside: Bool { play.session?.room?.id == room.id }
    /// With the people of the own room, who are known better than any list knows them.
    private var seen: RoomItem {
        guard isInside, let faces = play.session?.faces, !faces.isEmpty else { return room }
        return RoomItem(game: room.game, room: room.room, people: faces)
    }
    private var action: RoomAction {
        RoomAction(room.room, game: room.game, isMember: model.isMember, isInside: isInside)
    }

    var body: some View {
        content
            .contentShape(Rectangle())
            .onTapGesture(perform: open)
            .roomMenu(room)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(RoomWords.card(room, isInside: isInside))
            .accessibilityHint(tr("rooms.a11y.open"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, open)
            .accessibilityActions { RoomMenuItems(item: room, report: report) }
    }

    @ViewBuilder
    private var content: some View {
        if style == .grid || (style == .row && typeSize.isAccessibilitySize) {
            tall
        } else if style == .poster {
            poster
        } else {
            wide
        }
    }

    // MARK: Grid

    private var tall: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            CoverImage(room.game.cover, title: room.game.title, radius: OnvoRadius.xl) {
                FactPill(.people, RoomWords.seats(room.room), surface: .onArt).padding(10)
            }
            .overlay(alignment: .topLeading) { RoomChip(room: room.room, isInside: isInside).padding(10) }
            if typeSize.isAccessibilitySize {
                texts
                RoomJoinButton(action: action, size: .regular, fullWidth: true, tap: open)
            } else {
                HStack(alignment: .center, spacing: OnvoSpacing.md) {
                    RoomFaces(seen, size: 46)
                    texts
                    RoomJoinButton(action: action, tap: open)
                }
            }
        }
    }

    private var texts: some View {
        VStack(alignment: .leading, spacing: 3) {
            name
            gameTitle
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var name: some View {
        Text(verbatim: RoomWords.name(room.room))
            .onvoFont(.headline)
            .foregroundStyle(OnvoColor.text)
            .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
    }

    private var gameTitle: some View {
        Button { model.router.open(.game(GameTarget(room.game))) } label: {
            Text(PlayerText.title(of: room.game))
                .onvoFont(.label, weight: .regular)
                .foregroundStyle(OnvoColor.textSecondary)
                .lineLimit(1, large: 2)
                // A line of text alone is too low to hit.
                .padding(.vertical, 6)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .padding(.vertical, -6)
    }

    // MARK: Poster

    /// Without a button: the whole card opens the preview, and that has the Join.
    private var poster: some View { RoomPoster(room: room, isInside: isInside) }

    // MARK: Row

    private var wide: some View {
        HStack(spacing: OnvoSpacing.md) {
            RoomFaces(seen)
            VStack(alignment: .leading, spacing: 3) {
                name
                HStack(spacing: 6) {
                    Text(verbatim: RoomWords.standing(room.room, of: showsGame ? room.game : nil)).lineLimit(1)
                    if !room.room.allowedCountries.isEmpty { CountryFlags(codes: room.room.allowedCountries) }
                }
                .onvoFont(.label, weight: .regular)
                .foregroundStyle(OnvoColor.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(verbatim: RoomWords.seats(room.room))
                .onvoLabelFont(.meta, weight: .semibold)
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(room.room.occupied)))
                .foregroundStyle(OnvoColor.textSecondary)
                .fixedSize()
            RoomJoinButton(action: action, isShort: true, tap: open)
        }
        .padding(.vertical, OnvoSpacing.xs)
    }

    private func open() {
        // The own room needs no second look.
        if isInside { play.expand() } else { model.router.preview(room) }
    }
}

/// The room on the art of its game, for rails and for choosing one.
struct RoomPoster: View {
    let room: RoomItem
    var isInside = false

    var body: some View {
        ArtPoster(room.game, name: "\u{2068}\(room.room.name)\u{2069}", note: PlayerText.title(of: room.game)) {
            FactPill(.people, RoomWords.seats(room.room), surface: .onArt)
            Spacer(minLength: 0)
            // Its name is in the preview, and VoiceOver says it with the card.
            if let icon = isInside ? .door : RoomMark(room.room)?.icon {
                Icon(icon, filled: true, size: 14)
                    .frame(width: 26, height: 26)
                    .background(.black.opacity(0.62), in: Circle())
            }
        }
    }
}

/// The same art across a whole sheet, for the one game or room it is about.
struct GameBanner<Top: View>: View {
    private static var aspect: CGFloat { 2 }

    private let game: Game
    private let name: String
    private let note: String
    private let top: Top

    init(_ game: Game, name: String, note: String, @ViewBuilder top: () -> Top) {
        self.game = game
        self.name = name
        self.note = note
        self.top = top()
    }

    var body: some View {
        Color.clear
            .aspectRatio(Self.aspect, contentMode: .fit)
            // An iPad has more width than such a card needs.
            .frame(maxHeight: 220)
            .overlay { MeltingArt(game.cover, title: game.title, aspect: Self.aspect, start: 0.3) }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: name).onvoFont(.title2).lineLimit(1).minimumScaleFactor(0.8)
                    Text(verbatim: note).onvoFont(.meta).foregroundStyle(.white.opacity(0.8)).lineLimit(1)
                }
                .padding(OnvoSpacing.lg)
            }
            .overlay(alignment: .top) { HStack(spacing: OnvoSpacing.sm) { top }.padding(OnvoSpacing.md) }
            .foregroundStyle(.white)
            .onvoCorners(OnvoRadius.xxl)
            .artEdge(OnvoRadius.xxl)
            // White words stand on dark colors in both themes.
            .environment(\.colorScheme, .dark)
    }
}

/// Posters next to each other: two on a phone, more where there is room.
struct PosterGrid<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 240), spacing: OnvoSpacing.md)], spacing: OnvoSpacing.md, content: content)
            .padding(.horizontal, OnvoSpacing.page)
            .padding(.vertical, OnvoSpacing.sm)
    }
}

/// Nothing but the art of a game, which melts into its own colors under two lines of words. Rooms and the
/// games to open one for are the same card.
struct ArtPoster<Top: View>: View {
    private let game: Game
    private let name: String
    private let note: String
    private let top: Top

    init(_ game: Game, name: String, note: String, @ViewBuilder top: () -> Top) {
        self.game = game
        self.name = name
        self.note = note
        self.top = top()
    }

    var body: some View {
        Color.clear
            .aspectRatio(RoomCard.posterAspect, contentMode: .fit)
            .overlay { MeltingArt(game.cover, title: game.title, aspect: RoomCard.posterAspect) }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: name)
                        .onvoFont(.callout, weight: .semibold)
                        .lineLimit(2)
                        .minimumScaleFactor(0.9)
                    Text(note)
                        .onvoFont(.caption)
                        .foregroundStyle(.white.opacity(0.76))
                        .lineLimit(1)
                }
                .multilineTextAlignment(.leading)
                .padding(OnvoSpacing.md)
            }
            .overlay(alignment: .top) { HStack(spacing: OnvoSpacing.xs) { top }.padding(OnvoSpacing.sm) }
            .foregroundStyle(.white)
            .onvoCorners(OnvoRadius.xxl)
            .artEdge(OnvoRadius.xxl)
    }
}

extension AppRouter {
    func preview(_ item: RoomItem) {
        present(.roomPreview(RoomTarget(id: item.id, game: GameTarget(item.game), room: item.room, people: item.people)))
    }
}

/// Why a room is harder to enter, on its cover. Open rooms have none.
struct RoomChip: View {
    let room: Room
    var isInside = false

    var body: some View {
        if isInside {
            pill(.door, tr("rooms.state.yours"))
        } else if let mark = RoomMark(room) {
            pill(mark.icon, tr(mark.titleKey))
        }
    }

    private func pill(_ icon: OnvoIcon, _ text: String) -> some View { FactPill(icon, text, surface: .onArt) }
}

/// Join is lemon and a request is quiet, so the seats that are free right now stand out.
struct RoomJoinButton: View {
    let action: RoomAction
    var isShort = false
    var size = OnvoButtonStyle.Size.small
    var fullWidth = false
    let tap: () -> Void
    @State private var network = NetworkStatus.shared

    var body: some View {
        OnvoButton(RoomWords.button(action, isShort: isShort), kind: kind, size: size, fullWidth: fullWidth, action: tap)
            .fixedSize(horizontal: !fullWidth, vertical: false)
            .disabled(!action.isEnabled || (action.enters && !network.isOnline))
    }

    private var kind: OnvoButtonStyle.Kind {
        switch action {
        case .join, .back, .returnToSeat, .startHosting: .primary
        default: .secondary
        }
    }
}

/// The shape of a card while the first rooms load.
struct RoomCardSkeleton: View {
    var style = RoomCard.Style.grid

    var body: some View {
        switch style {
        case .poster:
            SkeletonBox(radius: OnvoRadius.xxl).aspectRatio(RoomCard.posterAspect, contentMode: .fit)
        case .grid:
            VStack(alignment: .leading, spacing: OnvoSpacing.md) {
                SkeletonBox().aspectRatio(16 / 9, contentMode: .fit)
                HStack {
                    lines
                    SkeletonBox(radius: 17).frame(width: 64, height: 34)
                }
            }
        case .row:
            HStack(spacing: OnvoSpacing.md) {
                SkeletonBox(radius: 27).frame(width: 54, height: 54)
                lines
                SkeletonBox(radius: 17).frame(width: 64, height: 34)
            }
            .padding(.vertical, OnvoSpacing.xs)
        }
    }

    private var lines: some View {
        VStack(alignment: .leading, spacing: 9) {
            SkeletonLine(width: 150)
            SkeletonLine(width: 96, height: 10)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#if DEBUG
#Preview("Cards") {
    ScrollView {
        VStack(spacing: OnvoSpacing.xl) {
            ForEach(RoomSamples.items) { RoomCard(room: $0) }
            ForEach(RoomSamples.items) { RoomCard(room: $0, style: .row) }
        }
        .padding(OnvoSpacing.page)
    }
    .roomPreviewSetting()
}
#endif
