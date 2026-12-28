import Foundation

/// The games of one genre on the front page of the Store, as many as fit on a shelf.
struct GenreShelf: Decodable, Sendable, Hashable, Identifiable {
    /// Nil for the games whose genre has too few for a shelf of its own.
    let category: GameCategory?
    /// All games of the genre, also those that are not here.
    let total: Int
    var items: [Game]

    var id: String { category?.rawValue ?? "more" }

    private enum CodingKeys: String, CodingKey { case category, total, items }

    init(category: GameCategory?, total: Int, items: [Game]) {
        self.category = category
        self.total = total
        self.items = items
    }

    /// Fails for a genre this version does not know, so that the shelf is left out.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        category = try c.decode(GameCategory.self, forKey: .category)
        items = c.readList(.items)
        total = max(c.read(.total, or: items.count), items.count)
    }

    /// The same shelves from a complete list of games, for a server that does not send them yet.
    /// The largest genre comes first.
    static func grouped(_ games: [Game]) -> [GenreShelf] {
        let genres = Dictionary(grouping: games, by: \.category)
        return GameCategory.allCases.compactMap { genre in genres[genre].map { GenreShelf(category: genre, total: $0.count, items: $0) } }
            .enumerated()
            .sorted { ($1.element.total, $0.offset) < ($0.element.total, $1.offset) }
            .map(\.element)
    }

    /// One game is no shelf. The ones that are alone in their genre stand together at the end.
    /// Empty when no genre has enough, because then a plain list of games says more.
    static func arranged(_ shelves: [GenreShelf], where isShown: (Game) -> Bool = { _ in true }) -> [GenreShelf] {
        let shown = shelves.map { GenreShelf(category: $0.category, total: $0.total, items: $0.items.filter(isShown)) }
        let full = shown.filter { $0.items.count > 1 }
        let alone = shown.filter { $0.items.count == 1 }.flatMap(\.items)
        guard !full.isEmpty, !alone.isEmpty else { return full }
        return full + [GenreShelf(category: nil, total: alone.count, items: alone)]
    }
}

struct GenreShelves: Decodable, Sendable {
    let sections: [GenreShelf]

    private enum CodingKeys: String, CodingKey { case sections }

    init(sections: [GenreShelf]) { self.sections = sections }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sections = try c.decode([Readable<GenreShelf>].self, forKey: .sections).compactMap(\.value)
    }
}
