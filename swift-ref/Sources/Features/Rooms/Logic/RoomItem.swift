import Foundation

/// One public room with the game it belongs to: everything a card needs.
struct RoomItem: Identifiable, Hashable {
    let game: Game
    let room: Room
    /// Those who show themselves, the host first. Nil when the server did not say.
    var people: [RoomFace]?

    var id: String { room.id }

    /// Drops rooms of another release, because the card of the game describes the live one.
    static func pair(_ entries: [RoomEntry], with games: [Game]) -> [RoomItem] {
        let byID = Dictionary(games.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return entries.compactMap { entry in
            guard let game = byID[entry.game], game.version == entry.version else { return nil }
            return RoomItem(game: game, room: entry.room, people: entry.people)
        }
    }

    static func arranged(_ items: [RoomItem]) -> [RoomItem] {
        let byID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return RoomEntry.arranged(byID.values.isEmpty ? [] : items.map(\.entry)).compactMap { byID[$0.id] }
    }

    /// For a page of many games: among rooms that are equally easy to enter, one of each game comes
    /// before the second one of any.
    static func mixed(_ items: [RoomItem]) -> [RoomItem] {
        var seen: [String: Int] = [:]
        let rounds = arranged(items).enumerated().map { index, item in
            let key = "\(item.room.rank)/\(item.game.id)"
            defer { seen[key, default: 0] += 1 }
            return (item: item, order: (item.room.rank, seen[key, default: 0], index))
        }
        return rounds.sorted { $0.order < $1.order }.map(\.item)
    }

    private var entry: RoomEntry { RoomEntry(game: game.id, version: game.version, room: room, people: people) }
}

/// The rooms on screen. Seats change in place, closed rooms leave, and new ones wait until
/// the reader asks for them, so no card ever moves under a finger.
struct RoomFeed: Equatable {
    /// The games that were asked for, in the pages in which they were loaded.
    private(set) var pages: [[Game]] = []
    private(set) var items: [RoomItem] = []
    /// Opened since the list was put in order.
    private(set) var arrivals: [RoomItem] = []

    var games: [Game] { pages.flatMap { $0 } }

    /// - Parameter isMixed: for many games. See `RoomItem.mixed`.
    mutating func append(_ games: [Game], _ entries: [RoomEntry], isMixed: Bool = false) {
        pages.append(games)
        let known = Set(items.map(\.id))
        let new = RoomItem.pair(entries, with: games).filter { !known.contains($0.id) }
        items += isMixed ? RoomItem.mixed(new) : RoomItem.arranged(new)
    }

    mutating func arrange(isMixed: Bool = false) { items = isMixed ? RoomItem.mixed(items) : RoomItem.arranged(items) }

    /// The newest answer about these games. Rooms of other games stay as they are.
    mutating func update(_ entries: [RoomEntry], of games: [Game]) {
        let asked = Set(games.map(\.id))
        let fresh = RoomItem.pair(entries, with: games)
        let byID = Dictionary(fresh.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        items = items.compactMap { asked.contains($0.game.id) ? byID[$0.id] : $0 }
        let known = Set(items.map(\.id))
        arrivals = RoomItem.arranged(arrivals.filter { !asked.contains($0.game.id) } + fresh.filter { !known.contains($0.id) })
    }

    mutating func showArrivals() {
        items = arrivals + items
        arrivals = []
    }

    /// For rows that are read from the start: new rooms go to the end.
    mutating func appendArrivals() {
        items += arrivals
        arrivals = []
    }

    /// The pages behind these games, for the next refresh.
    func pages(showing visible: Set<String>, atMost limit: Int) -> [[Game]] {
        let shown = pages.filter { page in page.contains { visible.contains($0.id) } }
        return Array((shown.isEmpty ? Array(pages.prefix(1)) : shown).prefix(limit))
    }
}

/// What the chips and the search field leave over.
struct RoomFilter: Equatable {
    var text = ""
    var openSeats = false
    var guests = false

    var isActive: Bool { openSeats || guests || !query.isEmpty }
    /// Only a search is active, so clearing it brings everything back.
    var isSearchOnly: Bool { !query.isEmpty && !openSeats && !guests }

    private var query: String { text.trimmed(to: GameLimits.search) }

    func matches(_ item: RoomItem, language: String) -> Bool {
        if openSeats, !item.room.hasOpenSeat { return false }
        if guests, !(item.game.allowsGuests && item.room.allowGuests) { return false }
        guard !query.isEmpty else { return true }
        return [item.room.name, item.game.title, item.game.manifest.text(in: language).title]
            .contains { $0.localizedCaseInsensitiveContains(query) }
    }
}

/// How often the app may ask. Every refusal for asking too often doubles the pause.
struct RoomPace: Equatable {
    static let step: TimeInterval = 8
    static let longest: TimeInterval = 60

    private(set) var pause: TimeInterval = 0
    private var until: Date = .distantPast

    func isOpen(at now: Date) -> Bool { now >= until }

    mutating func refused(at now: Date) {
        pause = min(Self.longest, max(Self.step, pause) * 2)
        until = now.addingTimeInterval(pause)
    }

    mutating func answered() { self = RoomPace() }
}
