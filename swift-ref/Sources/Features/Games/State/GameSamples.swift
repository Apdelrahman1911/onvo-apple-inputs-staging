#if DEBUG
import Foundation

/// Games for previews only. Nothing here asks a server.
enum GameSamples {
    static let games: [Game] = [
        make("mosslight", "Mosslight", .adventure, players: 1...8, rating: 4.6, votes: 38, creator: "lina"),
        make("glass-racers", "Glass Racers", .racing, players: 2...12, rating: 4.3, votes: 112, creator: "omar"),
        make("sky-signal", "Sky Signal", .puzzle, players: 1...1, rating: 4.9, votes: 9, creator: "maya", saved: true),
        make("tide-and-tower", "Tide and Tower, the Long Way Home", .strategy, players: 2...2, rating: nil, votes: 0, creator: "lina"),
        make("afterglow", "Afterglow", .party, players: 1...4, rating: 3.8, votes: 21, creator: "maya", saved: true),
        make("quiet-builders", "بناة الهدوء", .sandbox, players: 1...6, rating: 4.1, votes: 5, creator: "sami"),
    ].compactMap { $0 }

    static func source(_ games: [Game] = games) -> PageSource<Game> {
        PageSource { _ in ListPage(items: games, next: nil) }
    }

    static let waiting = PageSource<Game> { _ in
        try await Task.sleep(for: .seconds(3600))
        return ListPage(items: [], next: nil)
    }

    static func failing(_ error: APIError) -> PageSource<Game> { PageSource { _ in throw error } }

    private static func make(_ id: String, _ title: String, _ genre: GameCategory, players: ClosedRange<Int>, rating: Double?,
                             votes: Int, creator: String, saved: Bool = false) -> Game? {
        let json = """
        {"game":"\(id)","version":3,"sha256":"\(String(repeating: "0", count: 64))","title":"\(title)",
         "description":"Build, race and get lost together.","category":"\(genre.rawValue)",
         "online":\(players.upperBound > 1),"solo":\(players.lowerBound == 1),"guests":true,
         "minPlayers":\(players.lowerBound),"capacity":\(players.upperBound),"images":[],
         "creator":"\(creator)","creatorProfile":{"id":"\(creator)","displayName":"\(creator.capitalized)"},
         "ratingAverage":\(rating.map { "\($0)" } ?? "null"),
         "ratingCount":\(votes),"replyCount":0,"saved":\(saved)}
        """
        return try? JSONDecoder().decode(Game.self, from: Data(json.utf8))
    }
}

extension StoreModel {
    static func sample(_ source: PageSource<Game> = GameSamples.source()) -> StoreModel {
        StoreModel(grid: GameListModel(.store) { _ in source },
                   rated: source, newest: source)
    }
}
#endif
