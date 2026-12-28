import Foundation

/// Whether a result is what somebody typed, and not only a game that mentions it.
enum SearchMatch {
    /// - Parameters:
    ///   - words: as typed. Case, accents and one wrong letter in four do not count.
    ///   - onlyTitle: the name of its maker does not count.
    static func isClose(_ game: Game, to words: String, onlyTitle: Bool = false) -> Bool {
        let words = plain(words)
        guard words.count > 1 else { return false }
        let makers = onlyTitle ? [] : [game.creator, game.creatorProfile.displayName]
        let names = ([game.title] + makers + game.translations.values.map(\.title)).compactMap { $0 }.map(plain)
        if names.contains(where: { $0.contains(words) }) { return true }
        let allowed = min(words.count / 4, 2)
        guard allowed > 0 else { return false }
        return names.contains { name in
            ([name] + name.split(separator: " ").map(String.init)).contains { part in
                // Somebody who is still typing has only the start of the name.
                distance(Array(words), Array(part.prefix(words.count))) <= allowed || distance(Array(words), Array(part)) <= allowed
            }
        }
    }

    /// Everybody else keeps their place.
    static func ranked(_ games: [Game], for words: String) -> [Game] {
        let words = plain(words)
        func rank(_ game: Game) -> Int {
            let names = ([game.title] + game.translations.values.map(\.title)).compactMap { $0 }.map(plain)
            if names.contains(words) { return 0 }
            if names.contains(where: { $0.hasPrefix(words) }) { return 1 }
            return names.contains { $0.contains(" " + words) } ? 2 : 3
        }
        return games.enumerated().map { (rank($0.element), $0.offset, $0.element) }
            .sorted { ($0.0, $0.1) < ($1.0, $1.1) }.map(\.2)
    }

    private static func plain(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// How many letters have to be changed, added or taken away.
    private static func distance(_ a: [Character], _ b: [Character]) -> Int {
        var row = Array(0...b.count)
        for (i, letter) in a.enumerated() {
            var corner = row[0]
            row[0] = i + 1
            for (j, other) in b.enumerated() {
                let next = min(row[j + 1] + 1, row[j] + 1, corner + (letter == other ? 0 : 1))
                corner = row[j + 1]
                row[j + 1] = next
            }
        }
        return row[b.count]
    }
}

extension GameListModel {
    /// Games whose name begins with the words come before those that only have them somewhere, as long as
    /// nobody chose another order. Only on the first page: nothing moves up while somebody scrolls down.
    func ranked(_ games: [Game]) -> [Game] {
        guard origin == .store, shownQuery.sort == .standard, !shownQuery.text.isEmpty else { return games }
        return SearchMatch.ranked(Array(games.prefix(GamesAPI.pageSize)), for: shownQuery.text) + games.dropFirst(GamesAPI.pageSize)
    }

    /// The first result, when it is the one that was meant. An order the reader chose has no best match,
    /// and neither does a shelf, which keeps its own order.
    func bestMatch(in games: [Game]) -> Game? {
        guard origin == .store, shownQuery.sort == .standard, let first = games.first, SearchMatch.isClose(first, to: shownQuery.text) else { return nil }
        return first
    }
}
