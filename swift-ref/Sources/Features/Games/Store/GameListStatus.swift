import SwiftUI

/// What stands below the games of a list: placeholders, the next page, or why there is nothing.
struct GameListStatus<Placeholder: View, Empty: View>: View {
    let model: GameListModel
    /// How many rows are on screen, after hiding some.
    let shown: Int
    /// Empties the search field.
    let clearSearch: () -> Void
    @ViewBuilder let placeholder: () -> Placeholder
    @ViewBuilder let empty: () -> Empty

    private var list: PagedList<Game> { model.list }

    var body: some View {
        switch list.phase {
        case .idle, .loading:
            if shown == 0 { placeholder() }
        case .failed(let error):
            GamesFailure(error: error) { Task { await model.open() } }
        case .loaded:
            if let error = list.moreError {
                InlineErrorState(error: error) { Task { await list.loadMore() } }
            } else if list.hasMore, !list.isRefreshing, let error = list.refreshError {
                // Rows of an earlier visit can not be continued before the first page is there again.
                InlineErrorState(error: error) {
                    Task {
                        await list.load()
                        await list.loadMore()
                    }
                }
            } else if list.hasMore {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 72)
                    .accessibilityLabel(tr("common.loading"))
                    // Rows ask for the next page too. This also works when all of the last ones are hidden.
                    .task(id: list.items.count) { await list.loadMore() }
            } else if shown == 0 {
                if model.isNarrowed || !model.query.text.isEmpty { NoMatches(model: model, clearSearch: clearSearch) } else { empty() }
            }
        }
    }
}

/// One way back at a time: first the filters, which keep the words, then the words.
private struct NoMatches: View {
    let model: GameListModel
    let clearSearch: () -> Void

    var body: some View {
        EmptyState(art: .search, title: tr("games.none.title"), message: tr("games.none.body")) {
            if model.isNarrowed {
                OnvoButton(tr("games.filters.clear"), kind: .secondary) { Task { await model.clearFilters() } }
            } else {
                OnvoButton(tr("games.search.clear"), kind: .secondary, action: clearSearch)
            }
        }
    }
}

/// Games that could not be loaded, with nothing from an earlier visit.
struct GamesFailure: View {
    let error: APIError
    let retry: () -> Void

    var body: some View {
        let text = FailureText(error, isOnline: NetworkStatus.shared.isOnline)
        switch text.kind {
        case .offline:
            EmptyState(art: .offline, title: tr("games.offline.title"), message: tr("games.offline.body")) { button }
        case .rateLimited, .regionBlocked, .forbidden:
            ErrorState(error, retry: retry)
        default:
            EmptyState(art: .broken, title: tr("games.error.load")) { button }
        }
    }

    private var button: some View {
        OnvoButton(tr("games.error.retry"), icon: .refresh, kind: .secondary, action: retry)
    }
}

/// Cards that are still on their way, in the columns of the grid.
struct SkeletonGameGrid: View {
    let columns: Int
    var count = 8

    var body: some View {
        let grid = Array(repeating: GridItem(.flexible(), spacing: StoreLayout.gutter, alignment: .top), count: columns)
        LazyVGrid(columns: grid, spacing: StoreLayout.gutter) {
            ForEach(0..<count, id: \.self) { _ in SkeletonGameCard() }
        }
        .skeleton()
    }
}
