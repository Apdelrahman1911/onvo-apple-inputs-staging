import Foundation
import Observation

/// One search for everything on ONVO that can be found: games and people.
///
/// It has three steps, like the App Store: ideas before anybody types, quick suggestions while they do, and
/// the full results after Search.
@MainActor @Observable
final class SearchModel {
    enum Scope: Hashable {
        case all, games, people
        case genre(GameCategory)

        var isGames: Bool {
            switch self { case .games, .genre: true; case .all, .people: false }
        }
    }
    enum Stage: Equatable { case start, typing, results }

    let people: PeopleFinder
    let games: GameListModel
    let genres: GenreShelfModel
    let popular: GameShelf
    let words: RecentSearches
    let opened: RecentPeople

    var text = ""
    private(set) var scope = Scope.all
    /// The words that were searched with the button of the keyboard or a tap on a suggestion.
    private(set) var submitted: String?
    @ObservationIgnored private let typing: Debouncer

    init(people: PeopleFinder, games: GameListModel, genres: GenreShelfModel, popular: GameShelf, words: RecentSearches,
         opened: RecentPeople, delay: Duration = .milliseconds(250)) {
        self.people = people
        self.games = games
        self.genres = genres
        self.popular = popular
        self.words = words
        self.opened = opened
        typing = Debouncer(delay: delay)
    }

    convenience init(api: OnvoAPI, account: String?) {
        var byPlays = GameQuery()
        byPlays.sort = .popular
        self.init(people: PeopleFinder { try await api.users.search($0, limit: $1) }, games: GameListModel(.store, api: api),
                  genres: GenreShelfModel(api.games.shelves), popular: GameShelf(api.games.source(byPlays)),
                  words: RecentSearches(account: account), opened: RecentPeople(account: account))
    }

    // MARK: Words

    /// Without spaces around it and without the @ of a handle.
    var query: String { PeopleSearch.query(text) }

    /// Somebody who starts with an @ looks for a person.
    var wantsPerson: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("@") }

    /// The words, when they can be a username. Its profile opens without looking for it first.
    var handle: String? { !scope.isGames && UsernameRules.isValid(query) ? query : nil }

    /// Who has exactly this username.
    var named: Author? { scope.isGames ? nil : people.results?.first { $0.username.caseInsensitiveCompare(query) == .orderedSame } }

    /// Earlier searches. A single letter is no help to anybody.
    var recent: [String] { words.words.filter { $0.count > 1 } }

    var stage: Stage { query.isEmpty ? .start : submitted == query ? .results : .typing }

    /// After every change of the text.
    func typed() {
        let query = query
        if submitted != query { submitted = nil }
        people.typed(text)
        typing.cancel()
        guard !query.isEmpty else { return scope = .all }
        typing { [weak self] in await self?.find(query) }
    }

    /// - Parameter words: a suggestion instead of what stands in the field.
    func submit(_ words: String? = nil) {
        if let words { text = words }
        let query = query
        guard !query.isEmpty else { return }
        submitted = query
        self.words.remember(query)
        people.typed(text)
        typing.cancel()
        Task { await find(query) }
    }

    /// Whoever chooses what to look for wants results and no suggestions.
    func choose(_ next: Scope) {
        guard next != scope else { return }
        scope = next
        guard stage == .results else { return submit() }
        let query = query
        Task { await find(query) }
    }

    /// The button below an empty list takes the genre away as well.
    func genreChanged() {
        if case .genre = scope, games.query.category == nil { scope = .games }
    }

    private func find(_ query: String) async {
        await games.change { [scope] in
            $0.text = query
            switch scope {
            case .people: break
            case .games: $0.category = nil
            case .genre(let genre): $0.category = genre
            case .all:
                // Nothing on this page would say that they are on.
                $0.category = nil
                $0.mode = .all
                $0.sort = .standard
            }
        }
    }

    /// Earlier searches that go on from what is typed.
    var continued: [String] {
        recent.filter { $0.count > query.count && $0.lowercased().hasPrefix(query.lowercased()) }.prefix(2).map { $0 }
    }

    // MARK: Results

    /// The games belong to what is typed.
    var hasGames: Bool {
        guard games.shownQuery.text == query, !games.isChanging else { return false }
        return switch games.list.phase { case .loaded, .failed: true; case .idle, .loading: false }
    }

    /// The people belong to what is typed.
    var hasPeople: Bool { people.query == query && !people.isSearching }

    /// Somebody whose handle starts like this, and no game that is called so. A game of theirs is no reason
    /// to put it before them.
    func leadsWithPeople(_ people: [Author], _ games: [Game]) -> Bool {
        guard let person = people.first else { return false }
        if wantsPerson { return true }
        if let game = games.first, SearchMatch.isClose(game, to: query, onlyTitle: true) { return false }
        return games.isEmpty || person.username.lowercased().hasPrefix(query.lowercased())
            || person.name.lowercased().hasPrefix(query.lowercased())
    }

    // MARK: Ideas

    func open() async {
        async let genres: Void = genres.isSettled ? () : self.genres.load()
        async let popular: Void = popular.isSettled ? () : self.popular.load()
        _ = await (genres, popular)
    }
}
