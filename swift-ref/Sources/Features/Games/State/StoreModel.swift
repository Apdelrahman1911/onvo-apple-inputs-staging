import Foundation
import Observation

/// The shelves of the Store and the grid below them.
@MainActor @Observable
final class StoreModel {
    static let featuredCount = 4
    static let ratedCount = 9

    let grid: GameListModel
    let rated: GameShelf
    let genres: GenreShelfModel
    /// The newest games while the grid shows something else.
    private let newest: GameShelf

    init(grid: GameListModel, rated: PageSource<Game>, newest: PageSource<Game>,
         genres: GenreShelfModel.Source = .missing) {
        self.grid = grid
        self.rated = GameShelf(rated)
        self.newest = GameShelf(newest)
        self.genres = GenreShelfModel(genres)
        grid.willChange = { [weak self] in self?.keepNewest() }
    }

    convenience init(api: OnvoAPI) {
        var byRating = GameQuery()
        byRating.sort = .rating
        self.init(grid: GameListModel(.store, api: api),
                  rated: api.games.source(byRating), newest: api.games.source(), genres: api.games.shelves)
    }

    // MARK: Shelves

    /// The first games of the unfiltered newest list. They stay when a genre is chosen. A poster
    /// is all picture, so games without one wait for the list below, unless there are no others.
    func featured(where isShown: (Game) -> Bool) -> [Game] {
        let rows = showsNewest ? grid.list.items : newest.games
        let games = rows.filter(isShown)
        let posters = games.filter { $0.cover?.isEmpty == false }
        return Array((posters.isEmpty ? games : posters).prefix(Self.featuredCount))
    }

    /// Games with votes. Fewer than three are no ranking.
    func topRated(where isShown: (Game) -> Bool) -> [Game] {
        let games = rated.games.filter { $0.ratingCount > 0 && isShown($0) }.prefix(Self.ratedCount)
        return games.count < 3 ? [] : Array(games)
    }

    /// Filters by mode, order or words turn the Store into a list of results. A genre does not.
    var showsShelves: Bool { !grid.query.isFiltered && grid.query.text.isEmpty }

    // MARK: All games

    enum Catalog: Equatable {
        /// Shelves or a grid: the answer is on its way.
        case waiting
        case shelves([GenreShelf])
        case grid
    }

    /// What stands below the genres. Without a filter it is one shelf for each of them.
    func catalog(where isShown: (Game) -> Bool) -> Catalog {
        guard grid.shownQuery == GameQuery() else { return .grid }
        let known: [GenreShelf]
        if let shelves = genres.shelves {
            known = shelves
        } else if !genres.isSettled {
            if case .failed = grid.list.phase { return .grid }
            return .waiting
        } else {
            // Only with every game at hand. Shelves made from a part would hide the rest.
            guard !grid.list.hasMore else { return .grid }
            known = GenreShelf.grouped(grid.list.items)
        }
        let shelves = GenreShelf.arranged(known, where: isShown)
        return shelves.isEmpty ? .grid : .shelves(shelves)
    }

    private var showsNewest: Bool { grid.shownQuery == GameQuery() && !grid.list.items.isEmpty }

    private func keepNewest() {
        if showsNewest { newest.keep(Array(grid.list.items.prefix(GamesAPI.pageSize))) }
    }

    // MARK: Loading

    /// For every visit.
    func open(now: Date = Date()) async {
        let isOld = grid.isOld(now)
        let readsRated = isOld || !rated.isSettled
        let readsGenres = isOld || !genres.isSettled
        async let grid: Void = grid.open(now: now)
        async let rated: Void = readsRated ? self.rated.load() : ()
        async let genres: Void = readsGenres ? loadGenres() : ()
        _ = await (grid, rated, genres)
    }

    func refresh() async {
        async let grid: Void = grid.refresh()
        async let rated: Void = self.rated.load()
        async let newest: Void = showsNewest ? () : self.newest.load()
        async let genres: Void = loadGenres()
        _ = await (grid, rated, newest, genres)
    }

    private func loadGenres() async {
        await genres.load()
        grid.learn(genres.shelves ?? [])
    }

    /// While the Store stays open.
    func update() async {
        async let grid: Void = grid.update()
        async let rated: Void = self.rated.update()
        _ = await (grid, rated)
    }
}
