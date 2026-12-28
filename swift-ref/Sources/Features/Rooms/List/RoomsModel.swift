import Foundation
import Observation

/// The room directory: which games were asked, what is open there and what the filters leave.
@MainActor @Observable
final class RoomsModel {
    enum Phase {
        case idle, loading, loaded
        case failed(any Error)
    }

    private(set) var phase = Phase.idle
    private(set) var feed = RoomFeed()
    private(set) var isLoadingMore = false
    private(set) var hasMore = true
    /// Refreshes that failed in a row. One lost answer is nobody's business.
    private(set) var failures = 0
    /// Only rooms of these games. Empty means all of them.
    private(set) var games: [Game]
    var filter = RoomFilter()

    @ObservationIgnored let board: RoomBoard
    /// A game that is known by its address only.
    @ObservationIgnored private var unresolved: GameTarget?
    @ObservationIgnored private var offset = 0
    @ObservationIgnored private var generation = 0
    /// Games with a card on screen, and nothing else is asked again.
    @ObservationIgnored private var visible: [String: Int] = [:]
    @ObservationIgnored var isAtTop = true
    /// The rooms of all games, while some of them are chosen.
    @ObservationIgnored private var everything: Everything?

    private struct Everything {
        let feed: RoomFeed
        let offset: Int
        let hasMore: Bool
    }

    private static let enough = 8
    private static let pagesPerTurn = 4
    private static let pagesPerPoll = 3

    init(board: RoomBoard, game: GameTarget?) {
        self.board = board
        games = game?.card.map { [$0] } ?? []
        unresolved = game?.card == nil ? game : nil
    }

    /// A game to choose, with the number of its public rooms.
    struct OpenGame: Identifiable, Equatable {
        let game: Game
        let rooms: Int
        var id: String { game.id }
    }

    /// Games with an open room, for the slider. They stay while one of them is chosen.
    private(set) var openGames: [OpenGame] = []

    private func noteGames() {
        let counts = Dictionary(grouping: feed.items, by: \.game.id).mapValues(\.count)
        guard !hasGameFilter else {
            // A game that came from a link or from the search joins the others.
            let known = Set(openGames.map(\.id))
            openGames = games.filter { !known.contains($0.id) }.map { OpenGame(game: $0, rooms: counts[$0.id] ?? 0) } + openGames
            return
        }
        var seen = Set<String>()
        openGames = feed.items.compactMap { item in
            guard seen.insert(item.game.id).inserted else { return nil }
            return OpenGame(game: item.game, rooms: max(item.game.publicRooms ?? 0, counts[item.game.id] ?? 0))
        }
    }

    var isStale: Bool { failures >= 2 }
    var hasGameFilter: Bool { !games.isEmpty || unresolved != nil }

    func rooms(in language: String) -> [RoomItem] {
        filter.isActive ? feed.items.filter { filter.matches($0, language: language) } : feed.items
    }

    func arrivals(in language: String) -> Int {
        feed.arrivals.count { filter.matches($0, language: language) }
    }

    /// The chip is for games that turn guests away. Without one it would do nothing.
    var offersGuestFilter: Bool {
        filter.guests || feed.items.contains { !($0.game.allowsGuests && $0.room.allowGuests) }
    }

    // MARK: Loading

    func load() async {
        if case .loaded = phase { return }
        await refresh()
    }

    /// Starts over and puts the rooms in order. What is on screen stays until the answer is there.
    func refresh() async {
        generation += 1
        let current = generation
        if feed.items.isEmpty { phase = .loading }
        do {
            var next = RoomFeed()
            var position = 0
            var isMore = true
            try await resolveGame()
            if !games.isEmpty {
                next.append(games, try await board.directory(games, isRefresh: false) ?? [])
                isMore = false
            } else {
                (position, isMore) = try await fill(&next, from: 0)
            }
            guard generation == current else { return }
            next.arrange(isMixed: !hasGameFilter)
            (feed, offset, hasMore) = (next, position, isMore)
            noteGames()
            failures = 0
            phase = .loaded
        } catch {
            guard generation == current else { return }
            guard let shown = APIError.shown(error) else {
                if feed.items.isEmpty { phase = .idle }
                return
            }
            if case .loaded = phase, !feed.items.isEmpty { failures += 1 } else { phase = .failed(shown) }
        }
    }

    /// Adds the next games below. Also called while a filter leaves only a few rooms.
    func loadMore() async {
        guard case .loaded = phase, hasMore, !isLoadingMore else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        let current = generation
        var next = RoomFeed()
        do {
            let (position, isMore) = try await fill(&next, from: offset)
            guard generation == current else { return }
            for page in next.pages {
                let ids = Set(page.map(\.id))
                feed.append(page, next.items.filter { ids.contains($0.game.id) }.map(Self.entry), isMixed: true)
            }
            noteGames()
            (offset, hasMore) = (position, isMore)
        } catch {
            // Scrolling or the next refresh tries again.
            if generation == current, APIError.shown(error) != nil { failures += 1 }
        }
    }

    private static func entry(_ item: RoomItem) -> RoomEntry {
        RoomEntry(game: item.game.id, version: item.game.version, room: item.room, people: item.people)
    }

    private func fill(_ next: inout RoomFeed, from start: Int) async throws -> (Int, Bool) {
        var position = start
        for _ in 0..<Self.pagesPerTurn {
            let page = try await board.gamesWithRooms(offset: position)
            position += page.items.count
            // The Store already knows which games have no public room.
            let open = page.items.filter { $0.publicRooms != 0 }
            let entries = open.isEmpty ? [] : try await board.directory(open, isRefresh: false) ?? []
            if !page.items.isEmpty { next.append(page.items, entries) }
            if !page.hasMore || page.items.isEmpty { return (position, false) }
            if next.items.count >= Self.enough { break }
        }
        return (position, true)
    }

    private func resolveGame() async throws {
        guard let target = unresolved else { return }
        games = [try await board.card(target)]
        unresolved = nil
    }

    func choose(_ games: [Game]) {
        guard games.map(\.id) != self.games.map(\.id) || unresolved != nil else { return }
        if !hasGameFilter, case .loaded = phase { everything = Everything(feed: feed, offset: offset, hasMore: hasMore) }
        self.games = games
        unresolved = nil
        if games.isEmpty, let everything {
            // Back to the list as it was, and the answer that is on its way brings it up to date.
            (feed, offset, hasMore) = (everything.feed, everything.offset, everything.hasMore)
            self.everything = nil
            phase = .loaded
        } else {
            let ids = Set(games.map(\.id))
            let known = (everything?.feed.items ?? []).filter { ids.contains($0.game.id) }
            feed = RoomFeed()
            hasMore = true
            phase = .idle
            if !known.isEmpty {
                feed.append(games, known.map(Self.entry))
                phase = .loaded
            }
        }
        Task { await refresh() }
    }

    /// The games of a link, which only names them.
    func choose(ids: [String]) async throws { choose(try await board.api.games.cards(ids)) }

    // MARK: Staying current

    func appeared(_ item: RoomItem) { visible[item.game.id, default: 0] += 1 }

    func disappeared(_ item: RoomItem) {
        let left = (visible[item.game.id] ?? 0) - 1
        visible[item.game.id] = left > 0 ? left : nil
    }

    func poll() async {
        guard case .loaded = phase, NetworkStatus.shared.isOnline else { return }
        let current = generation
        do {
            for page in feed.pages(showing: Set(visible.keys), atMost: Self.pagesPerPoll) where !page.isEmpty {
                guard let entries = try await board.directory(page, isRefresh: true), generation == current else { return }
                var next = feed
                next.update(entries, of: page)
                // Most rounds bring nothing new, and then nothing is drawn again.
                if next != feed { withOnvoAnimation { feed = next } }
            }
            if failures != 0 { failures = 0 }
            if isAtTop, !feed.arrivals.isEmpty { showArrivals() }
        } catch {
            if generation == current, APIError.shown(error) != nil { failures += 1 }
        }
    }

    func showArrivals() { withOnvoAnimation { feed.showArrivals() } }
}
