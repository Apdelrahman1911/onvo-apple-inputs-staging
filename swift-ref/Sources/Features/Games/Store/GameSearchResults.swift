import SwiftUI

/// What a search found: the game that was meant as a large card, and the others as rows. When there is only
/// that one, more of its kind follow.
struct GameSearchResults: View {
    let model: GameListModel
    let showsFilters: Bool
    let clearSearch: () -> Void

    private var taps = GameTaps()

    /// - Parameter showsFilters: false when the page around it has the genres already.
    init(model: GameListModel, showsFilters: Bool = true, clearSearch: @escaping () -> Void) {
        self.model = model
        self.showsFilters = showsFilters
        self.clearSearch = clearSearch
    }

    var body: some View {
        let games = model.ranked(model.list.items.filter(taps.shows))
        let best = model.bestMatch(in: games)
        let isAlone = best != nil && games.count == 1 && !model.list.hasMore
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: .sectionHeaders) {
                if !games.isEmpty { OfflineBanner(tr("games.offline.saved")) }
                Section {
                    Group {
                        if let best {
                            SearchGameHit(game: best, isBest: true).padding(.vertical, OnvoSpacing.sm)
                            if games.count > 1 {
                                SectionHeader(tr("games.search.others"))
                                    .padding(.horizontal, OnvoSpacing.page)
                                    .padding(.top, OnvoSpacing.lg)
                                    .padding(.bottom, OnvoSpacing.xs)
                            }
                        }
                        ForEach(best == nil ? games : Array(games.dropFirst())) { game in
                            SearchGameHit(game: game, isBest: false)
                                .onAppear { model.list.loadMore(after: game) }
                        }
                    }
                    // Rows of the last words, while the next ones are on their way.
                    .opacity(model.isChanging ? 0.45 : 1)
                    if isAlone, let best { SimilarGames(game: best) }
                    GameListStatus(model: model, shown: games.count, clearSearch: clearSearch) {
                        SkeletonList(6, spacing: OnvoSpacing.lg) { SkeletonGameRow() }.padding(.vertical, OnvoSpacing.sm)
                    } empty: {
                        EmptyView()
                    }
                } header: {
                    if showsFilters, model.query != model.base { GenreBar(model: model, margin: OnvoSpacing.page) }
                }
            }
            .padding(.bottom, OnvoSpacing.xl)
            .readableWidth()
        }
        .scrollDismissesKeyboard(.immediately)
        .refreshes { await model.refresh() }
        .onvoAnimation(OnvoMotion.fade, value: model.isChanging)
        .background(OnvoColor.canvas.ignoresSafeArea())
        .announcesResults(of: model)
        .onChange(of: NetworkStatus.shared.isOnline) { _, isOnline in
            if isOnline { Task { await model.refresh() } }
        }
    }
}

/// More of the same genre, when a search found only one game.
struct SimilarGames: View {
    let game: Game
    private var taps = GameTaps()
    @State private var games: [Game] = []
    @Environment(AppModel.self) private var app

    init(game: Game) { self.game = game }

    var body: some View {
        // The task needs a view also while there is nothing to show.
        VStack(spacing: 0) {
            if !games.isEmpty {
                MoreGamesRail(games: games, title: tr("games.search.similar"), page: game.id)
                    .padding(.top, OnvoSpacing.shelf)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity)
        .onvoAnimation(OnvoMotion.fade, value: games.isEmpty)
        .task(id: game.id) {
            let query = GameQuery(category: game.category, sort: .popular)
            guard let page = try? await app.api.games.list(query, limit: 12), !Task.isCancelled else { return }
            games = page.items.filter { $0.id != game.id && taps.shows($0) }
        }
    }
}
