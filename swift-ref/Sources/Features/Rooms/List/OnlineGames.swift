import SwiftUI

/// Games with rooms, page by page, with a search that follows the typing.
@MainActor @Observable
final class OnlineGameSearch {
    let list: PagedList<Game>
    var text = "" {
        didSet { if query(text) != query(oldValue) { search() } }
    }

    @ObservationIgnored private let api: OnvoAPI
    @ObservationIgnored private let pause = Debouncer(delay: .milliseconds(180))

    init(api: OnvoAPI) {
        self.api = api
        list = PagedList(api.games.source(GameQuery(mode: .online, sort: .popular)))
    }

    private func query(_ text: String) -> GameQuery {
        GameQuery(text: text.trimmed(to: GameLimits.search), mode: .online, sort: .popular)
    }

    private func search() {
        let query = query(text)
        pause { [list, api] in await list.change(to: api.games.source(query)) }
    }
}

/// The rows of a search for a multiplayer game. Each use brings its own row.
struct OnlineGameList<Row: View, Footer: View>: View {
    let search: OnlineGameSearch
    /// Posters next to each other, instead of rows.
    var isGrid = false
    @ViewBuilder let row: (Game) -> Row
    /// Shown when nobody searches, for what the list can not offer.
    @ViewBuilder let footer: () -> Footer

    var body: some View {
        LazyVStack(spacing: 0) {
            if !search.list.items.isEmpty {
                if isGrid { PosterGrid { games } } else { games }
                if let error = search.list.moreError {
                    InlineErrorState(error: error) { Task { await search.list.loadMore() } }
                } else if search.list.hasMore {
                    ProgressView().padding(OnvoSpacing.lg)
                }
            } else if search.list.isEmpty {
                EmptyState(art: .search, title: tr("rooms.filter.noGames"))
            } else if case .failed(let error) = search.list.phase {
                ErrorState(error) { Task { await search.list.refresh() } }
            } else if isGrid {
                PosterGrid { ForEach(0 ..< 6, id: \.self) { _ in RoomCardSkeleton(style: .poster) } }.skeleton()
            } else {
                SkeletonList(7, spacing: OnvoSpacing.lg) { SkeletonGameRow() }.padding(.top, OnvoSpacing.sm)
            }
            if search.text.isEmpty { footer() }
        }
        .task { await search.list.load() }
    }

    private var games: some View {
        ForEach(search.list.items) { game in
            row(game).onAppear { search.list.loadMore(after: game) }
        }
    }
}

/// A game in a list to choose from.
struct RoomGameRow<Accessory: View>: View {
    let game: Game
    @ViewBuilder let accessory: () -> Accessory

    var body: some View {
        HStack(spacing: OnvoSpacing.md) {
            GameLine(game: game)
            accessory()
        }
        .padding(.horizontal, OnvoSpacing.page)
        .padding(.vertical, OnvoSpacing.sm)
        .contentShape(Rectangle())
    }
}
