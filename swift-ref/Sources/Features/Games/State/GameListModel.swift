import Foundation
import Observation

/// The first games of every list of the Store that was seen, so that a genre opens with a tap and not after an answer.
@MainActor
final class GameMemory {
    /// For all lists of the Store: the grid, and the page of a genre.
    static let store = GameMemory()

    private var games: [GameQuery: [Game]] = [:]

    subscript(query: GameQuery) -> [Game]? {
        get { games[query] }
        // Words are typed once. Lists of them would only pile up.
        set { if query.text.isEmpty { games[query] = newValue.map { Array($0.prefix(GamesAPI.pageSize)) } } }
    }

    /// The shelves have the games of each genre already, in the order of the Store.
    func learn(_ shelves: [GenreShelf]) {
        for shelf in shelves {
            guard let category = shelf.category, !shelf.items.isEmpty, games[GameQuery(category: category)] == nil else { continue }
            games[GameQuery(category: category)] = shelf.items.sorted { ($0.publishedAt ?? .distantPast) > ($1.publishedAt ?? .distantPast) }
        }
    }
}

/// Games that can be searched, filtered and sorted: the Store grid, a genre, a shelf.
@MainActor @Observable
final class GameListModel {
    enum Origin: Equatable {
        case store, saved, played

        init(_ shelf: AppLink.LibraryShelf) { self = shelf == .saved ? .saved : .played }

        /// The name of the order that sends no `sort`.
        var standardSortKey: String {
            switch self {
            case .store: "games.sort.newest"
            case .saved: "games.sort.saved"
            case .played: "games.sort.played"
            }
        }
    }

    typealias Source = (GameQuery) -> PageSource<Game>

    let origin: Origin
    /// What this list always filters by, such as the genre of its page.
    let base: GameQuery
    let list: PagedList<Game>
    /// What the controls say.
    private(set) var query: GameQuery
    /// What the rows on screen answer to.
    private(set) var shownQuery: GameQuery
    /// Rows of the last query are still on screen.
    private(set) var isChanging = false
    /// Counts finished changes, for VoiceOver.
    private(set) var changes = 0

    @ObservationIgnored var willChange: () -> Void = {}
    @ObservationIgnored private let source: Source
    @ObservationIgnored private let memory: GameMemory
    @ObservationIgnored private var turn = 0
    @ObservationIgnored private var loadedAt: Date?
    /// Rows that left the shelf of saved games, and where they were.
    @ObservationIgnored private var taken: [String: (index: Int, game: Game)] = [:]

    init(_ origin: Origin, base: GameQuery = GameQuery(), memory: GameMemory? = nil, source: @escaping Source) {
        self.origin = origin
        self.base = base
        self.source = source
        self.memory = memory ?? GameMemory()
        query = base
        shownQuery = base
        list = PagedList(source(base), prefetchDistance: 6)
        if let known = self.memory[base] { list.start(with: known) }
    }

    convenience init(_ origin: Origin, base: GameQuery = GameQuery(), api: OnvoAPI) {
        self.init(origin, base: base, memory: origin == .store ? .store : nil) { query in
            switch origin {
            case .store: api.games.source(query)
            case .saved: api.library.source(.saved, query)
            case .played: api.library.source(.played, query)
            }
        }
    }

    // MARK: Loading

    /// For every visit: loads the first time, and again when the last time was a while ago.
    func open(now: Date = Date()) async {
        guard isOld(now) else {
            await list.load()
            loaded(now)
            return
        }
        await refresh(now: now)
    }

    /// Loaded, but a while ago.
    func isOld(_ now: Date = Date()) -> Bool { loadedAt.map { now.timeIntervalSince($0) > 60 } ?? false }

    func refresh(now: Date = Date()) async {
        await list.refresh()
        loaded(now)
    }

    private func loaded(_ now: Date) {
        remember()
        if case .loaded = list.phase, list.refreshError == nil, loadedAt == nil || now > loadedAt! { loadedAt = now }
    }

    /// New numbers and pictures in their old places. Nothing moves under the finger.
    func update() async {
        guard !isChanging, !list.items.isEmpty else { return }
        let current = turn
        guard let page = try? await source(query).load(nil), page.failure == nil, current == turn, !Task.isCancelled else { return }
        let shown = Dictionary(list.items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for game in page.items {
            if let old = shown[game.id], old != game { list.replace(game) }
        }
    }

    // MARK: Filtering

    /// Games by genre that came from somewhere else.
    func learn(_ shelves: [GenreShelf]) { memory.learn(shelves) }

    private func remember() {
        if case .loaded = list.phase, !isChanging, !list.items.isEmpty { memory[shownQuery] = list.items }
    }

    /// Starts from the top with another query. A second change in between wins. Games that are known already are there at once.
    func change(_ edit: (inout GameQuery) -> Void) async {
        var next = query
        edit(&next)
        guard next != query else { return }
        willChange()
        remember()
        let known = memory[next]
        query = next
        turn += 1
        let current = turn
        isChanging = known == nil
        if known != nil { shownQuery = next }
        taken = [:]
        await list.change(to: source(next), showing: known)
        guard current == turn else { return }
        shownQuery = next
        isChanging = false
        changes += 1
        remember()
    }

    /// Genre, mode and order. The words in the search field have a button of their own.
    func clearFilters() async {
        await change { [base] in
            $0.category = base.category
            $0.mode = base.mode
            $0.sort = base.sort
        }
    }

    /// Something that "Clear filters" would reset.
    var isNarrowed: Bool { query.category != base.category || query.mode != base.mode || query.sort != base.sort }

    // MARK: The shelf of saved games

    /// A game that lost its bookmark leaves the shelf, and comes back to its place with Undo or
    /// after a failure. Returns the ones that left.
    func follow(_ saved: [String: Bool]) -> [Game] {
        guard origin == .saved else { return [] }
        var left: [Game] = []
        for (index, game) in list.items.enumerated() where saved[game.id] == false {
            taken[game.id] = (index, game)
            left.append(game)
        }
        left.forEach { list.remove(id: $0.id) }
        // From the top down, so that every index means what it meant.
        for (id, place) in taken.sorted(by: { $0.value.index < $1.value.index }) where saved[id] != false {
            taken[id] = nil
            if !list.items.contains(where: { $0.id == id }) { list.insert(place.game, at: place.index) }
        }
        return left
    }

    /// Something was saved elsewhere and is not on this shelf yet.
    func misses(_ saved: [String: Bool]) -> Bool {
        guard origin == .saved, query == base else { return false }
        let known = Set(list.items.map(\.id))
        return saved.contains { $0.value && !known.contains($0.key) }
    }
}
