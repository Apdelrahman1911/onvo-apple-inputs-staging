import SwiftUI

/// Rooms that are open right now, side by side: of the popular games, or of one game.
///
/// The rail runs to both edges and brings its own margins. It is not there after an error and offline. Without any
/// open room the popular games offer to be hosted instead.
struct RoomRail: View {
    let game: GameTarget?
    /// Where the first card starts.
    var margin = OnvoSpacing.page
    /// Above and below, on pages where the rail stands between other things. Only while it is there.
    var air: CGFloat = 0
    /// Closer together, for a place between the posts.
    var isInFeed = false
    @Environment(RoomBoard.self) private var board

    var body: some View { Rail(game: game, margin: margin, air: air, isInFeed: isInFeed, board: board).id(ObjectIdentifier(board)) }
}

private struct Rail: View {
    @State private var model: RoomRailModel
    @State private var network = NetworkStatus.shared
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize

    private let margin: CGFloat
    private let air: CGFloat
    private let isInFeed: Bool

    init(game: GameTarget?, margin: CGFloat, air: CGFloat, isInFeed: Bool, board: RoomBoard) {
        self.margin = margin
        self.air = air
        self.isInFeed = isInFeed
        _model = State(initialValue: game == nil ? board.popular : RoomRailModel(game: game, board: board))
    }

    /// The popular games always have something to show, so their rail keeps its place from the start.
    private var isWaiting: Bool { model.game == nil && model.isWaiting }
    private var isShown: Bool { network.isOnline && (isWaiting || !model.rooms.isEmpty || !model.hosts.isEmpty) }
    private var width: CGFloat { typeSize.isAccessibilitySize ? 260 : isInFeed ? 156 : 172 }

    var body: some View {
        // Something has to stay in place to keep asking.
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            if isShown {
                SectionHeader(tr(title),
                              actionTitle: tr("rooms.seeAll"), action: seeAll)
                    .padding(.horizontal, margin)
                if isWaiting { skeleton } else if model.rooms.isEmpty { hosts } else { rail }
            }
        }
        .padding(.vertical, isShown ? air : 0)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onvoAnimation(value: isShown)
        .roomReports()
        .whileVisible(every: RoomPace.step) { await model.refresh() }
    }

    private var title: String {
        if model.rooms.isEmpty, !isWaiting { return "rooms.startWithFriends" }
        return model.game == nil ? "rooms.playingNow" : "rooms.title"
    }

    private var rail: some View {
        posters {
            ForEach(model.rooms) { RoomCard(room: $0, style: .poster).frame(width: width).transition(.opacity) }
        }
    }

    /// The same cards in the same place, so that a room that opens changes nothing around it.
    private var hosts: some View {
        posters {
            ForEach(model.hosts) { game in
                HostGameTile(game: game) {
                    let router = app.router
                    router.asMember(.host) { router.present(.createRoom(GameTarget(game))) }
                }
                .frame(width: width)
                .transition(.opacity)
            }
        }
    }

    private func posters(@ViewBuilder _ cards: () -> some View) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: isInFeed ? OnvoSpacing.feed : OnvoSpacing.md) { cards() }.scrollTargetLayout()
        }
        .contentMargins(.horizontal, margin, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .scrollClipDisabled()
    }

    /// As tall as the cards that are coming.
    private var skeleton: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: width / RoomCard.posterAspect)
            .overlay(alignment: .leading) {
                HStack(spacing: isInFeed ? OnvoSpacing.feed : OnvoSpacing.md) {
                    ForEach(0..<4, id: \.self) { _ in RoomCardSkeleton(style: .poster).frame(width: width) }
                }
                .fixedSize()
                .padding(.horizontal, margin)
            }
            .clipped()
            .skeleton()
    }

    private func seeAll() {
        if let game = model.game { app.router.open(.rooms(game)) } else { app.router.open(AppLink.rooms(games: [])) }
    }
}

#if DEBUG
#Preview { ScrollView { RoomRail(game: nil) }.roomPreviewSetting() }
#endif
