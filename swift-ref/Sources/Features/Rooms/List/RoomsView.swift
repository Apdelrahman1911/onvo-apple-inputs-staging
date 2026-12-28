import SwiftUI

/// Public rooms: find a seat in seconds, or open a room. For every game, or for one.
struct RoomsView: View {
    let game: GameTarget?
    @Environment(RoomBoard.self) private var board

    var body: some View {
        RoomDirectory(game: game, board: board).id(ObjectIdentifier(board))
    }
}

private struct RoomDirectory: View {
    @State private var model: RoomsModel
    @State private var isFiltering = false
    @State private var scroll = RoomScroll()
    @AppStorage("rooms.layout") private var style = RoomCard.Style.grid
    @State private var network = NetworkStatus.shared
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize
    private let isOneGame: Bool

    init(game: GameTarget?, board: RoomBoard) {
        _model = State(initialValue: RoomsModel(board: board, game: game))
        isOneGame = game != nil
    }

    private var rooms: [RoomItem] { model.rooms(in: L.shared.locale.rawValue) }
    /// The empty page has its own way to host.
    private var showsHostButton: Bool {
        guard case .loaded = model.phase else { return false }
        return !model.feed.items.isEmpty
    }

    var body: some View {
        let rooms = rooms
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                    top
                    Section {
                        content(rooms)
                            .padding(.horizontal, OnvoSpacing.page)
                            .padding(.top, OnvoSpacing.sm)
                            .padding(.bottom, OnvoSpacing.xxl)
                    } header: {
                        RoomFilterBar(model: model, style: $style, offersStyles: !isPlain)
                    }
                }
                .frame(maxWidth: OnvoSize.wide)
                .frame(maxWidth: .infinity)
                // On the whole list, because its rows come and go while it scrolls.
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .scrollView).minY } action: { offset in
                    scroll.moved(to: offset)
                    model.isAtTop = offset > -40
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .refreshes { await model.refresh() }
            .overlay(alignment: .top) { pill(reader) }
            .onChange(of: app.router.stacks[.games]?.retaps) {
                withOnvoAnimation { reader.scrollTo(RoomScroll.top, anchor: .top) }
                Task { await model.refresh() }
            }
        }
        .background(OnvoColor.canvas)
        .barTitle(tr("rooms.title"), subtitle: isOneGame ? model.games.first.map(PlayerText.title) : nil)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { hostButton }
        .roomReports()
        .sheet(isPresented: $isFiltering) {
            GameFilterSheet(chosen: model.games, api: app.api) { model.choose($0) }
        }
        .task { await model.load() }
        .onChange(of: app.router.roomGames, initial: true) { _, games in open(games) }
        .task(id: SearchKey(filter: model.filter, found: rooms.count, isLoading: model.isLoadingMore)) { await keepLooking(rooms.count) }
        .whileVisible(every: RoomPace.step) { await model.poll() }
        .onChange(of: network.isOnline) { _, isOnline in
            if isOnline { Task { await model.refresh() } }
        }
    }

    private func open(_ games: [String]) {
        guard !isOneGame, !games.isEmpty else { return }
        app.router.roomGames = []
        Task {
            do { try await model.choose(ids: games) } catch { app.toasts.failure(error) }
        }
    }

    // MARK: Parts

    private var top: some View {
        VStack(spacing: OnvoSpacing.lg) {
            SearchField(text: $model.filter.text, prompt: tr("rooms.search"), isLoading: model.isLoadingMore && !model.filter.text.isEmpty)
                .padding(.horizontal, OnvoSpacing.page)
            if showsGames { RoomGameSlider(model: model) { isFiltering = true } }
        }
        .padding(.top, OnvoSpacing.sm)
        .padding(.bottom, showsGames ? OnvoSpacing.xs : 0)
        .id(RoomScroll.top)
    }

    /// Not on the page of one game, and not to choose between one.
    private var showsGames: Bool { !isOneGame && (model.openGames.count > 1 || model.hasGameFilter) }
    /// The art of a chosen game would only repeat itself.
    private var isPlain: Bool { isOneGame || model.games.count == 1 }
    private var shape: RoomCard.Style { isPlain ? .row : style }

    @ViewBuilder
    private func content(_ rooms: [RoomItem]) -> some View {
        switch model.phase {
        case .idle, .loading:
            if network.isOnline { skeleton } else { offline }
        case .failed(let error):
            if RoomProblem(error) == .offline, !network.isOnline {
                offline
            } else {
                ErrorState(message: tr("rooms.error")) { Task { await model.refresh() } }
            }
        case .loaded:
            if !rooms.isEmpty {
                grid(rooms)
            } else if !network.isOnline {
                offline
            } else if model.isLoadingMore || looksFurther(rooms.count) {
                skeleton
            } else if model.filter.isActive, !model.feed.items.isEmpty {
                noMatch
            } else {
                RoomsEmpty(games: model.hasGameFilter ? model.games : model.feed.games, isFiltered: model.hasGameFilter) { host($0) }
            }
        }
    }

    private func grid(_ rooms: [RoomItem]) -> some View {
        VStack(spacing: OnvoSpacing.lg) {
            if !network.isOnline { OfflineBanner(tr("rooms.offline.body")).padding(.horizontal, -OnvoSpacing.page) }
            LazyVGrid(columns: columns, alignment: .leading, spacing: shape == .grid ? OnvoSpacing.xl : OnvoSpacing.lg) {
                ForEach(rooms) { item in
                    RoomCard(room: item, style: shape, showsGame: !isPlain)
                        .transition(.opacity)
                        .onAppear {
                            model.appeared(item)
                            if item.id == rooms.last?.id { Task { await model.loadMore() } }
                        }
                        .onDisappear { model.disappeared(item) }
                }
            }
            if model.isLoadingMore { ProgressView().frame(maxWidth: .infinity).padding(OnvoSpacing.md) }
        }
    }

    private var columns: [GridItem] {
        // Large text needs the whole width for each card.
        if typeSize.isAccessibilitySize { return [GridItem(.flexible())] }
        return [GridItem(.adaptive(minimum: shape == .grid ? 300 : 340), spacing: OnvoSpacing.xl, alignment: .top)]
    }

    private var skeleton: some View {
        LazyVGrid(columns: columns, spacing: shape == .grid ? OnvoSpacing.xl : OnvoSpacing.lg) {
            ForEach(0..<(shape == .grid ? 6 : 8), id: \.self) { _ in RoomCardSkeleton(style: shape) }
        }
        .skeleton()
    }

    private var offline: some View {
        EmptyState(art: .offline, title: tr("rooms.offline.title"), message: tr("rooms.offline.body")) {
            OnvoButton(tr("rooms.retry"), kind: .secondary) { Task { await model.refresh() } }
        }
        .padding(.top, OnvoSpacing.xxl)
    }

    private var noMatch: some View {
        EmptyState(art: .search, title: tr("rooms.none.title"), message: tr("rooms.none.body")) {
            OnvoButton(tr(model.filter.isSearchOnly ? "rooms.none.clearSearch" : "rooms.filter.clear"), kind: .secondary) {
                withOnvoAnimation { model.filter = RoomFilter() }
            }
        }
        .padding(.top, OnvoSpacing.xxl)
    }

    // MARK: Floating

    @ViewBuilder
    private func pill(_ reader: ScrollViewProxy) -> some View {
        Group {
            if model.arrivals(in: L.shared.locale.rawValue) > 0 {
                OnvoButton(tr("rooms.newRooms"), icon: .arrowUp, kind: .glass, size: .small) {
                    model.showArrivals()
                    withOnvoAnimation { reader.scrollTo(RoomScroll.top, anchor: .top) }
                }
            } else if model.isStale, network.isOnline {
                FactPill(.alert, tr("rooms.stale")).padding(4).glass(.regular, in: Capsule())
            }
        }
        // Below the chips, which stay at the top.
        .padding(.top, scroll.isAway ? 60 : showsGames ? 240 : 112)
        .transition(.move(edge: .top).combined(with: .opacity))
        .onvoAnimation(value: model.feed.arrivals.isEmpty)
        .onvoAnimation(value: model.isStale)
    }

    /// In the bar, because a button over the list would lie on the Join of a room.
    @ToolbarContentBuilder
    private var hostButton: some ToolbarContent {
        if showsHostButton {
            ToolbarItem(placement: .topBarTrailing) {
                Button { host(isOneGame || model.games.count == 1 ? model.games.first : nil) } label: {
                    Icon(.plus, size: 20).foregroundStyle(OnvoColor.onAction)
                }
                .prominentBarButton()
                .accessibilityLabel(hostTitle)
            }
        }
    }

    private var hostTitle: String { tr(app.isMember ? "rooms.create" : "rooms.signInToHost") }

    private func host(_ game: Game?) {
        let router = app.router
        router.asMember(.host) { router.present(.createRoom(game.map { GameTarget($0) })) }
    }

    // MARK: Searching

    private struct SearchKey: Equatable {
        let filter: RoomFilter
        let found: Int
        let isLoading: Bool
    }

    /// "Nothing found" has to wait until there is nowhere left to look.
    private func looksFurther(_ found: Int) -> Bool {
        model.filter.isActive && found < 4 && model.hasMore && !model.isStale
    }

    /// Looks through more games while a filter leaves few rooms.
    private func keepLooking(_ found: Int) async {
        guard looksFurther(found), !model.isLoadingMore else { return }
        guard (try? await Task.sleep(for: .milliseconds(350))) != nil else { return }
        // Not part of this task: the next letter must not stop a page on its way.
        Task { await model.loadMore() }
    }
}

/// Which way the list moves, so that the button gets out of the way.
@MainActor @Observable
final class RoomScroll {
    nonisolated static let top = "rooms.top"

    private(set) var isAway = false

    func moved(to offset: CGFloat) {
        let isAway = offset < -40
        if isAway != self.isAway { self.isAway = isAway }
    }
}

#if DEBUG
#Preview("Rooms") { NavigationStack { RoomsView(game: nil) }.roomPreviewSetting() }
#Preview("Arabic, large") {
    NavigationStack { RoomsView(game: nil) }.roomPreviewSetting()
        .environment(\.layoutDirection, .rightToLeft)
        .dynamicTypeSize(.accessibility3)
}
#endif
