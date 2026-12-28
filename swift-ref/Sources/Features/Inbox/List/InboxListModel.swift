import Foundation
import Observation

/// What the reader chose above the list, and where they are in it.
@MainActor @Observable
final class InboxListModel {
    var filter = InboxFilter.all {
        didSet {
            guard filter != oldValue else { return }
            query = ""
            held = nil
        }
    }
    var query = "" { didSet { if query != oldValue { searchPeople() } } }
    /// Accounts on ONVO that fit the search.
    private(set) var people: [Author] = []
    private(set) var isLoadingMore = false
    /// Grows when a load has ended and the end of the list may have to ask again.
    private(set) var round = 0
    @ObservationIgnored private var wasAskedAgain = false
    /// The rows as they were when the reader left the top. News waits until they come back.
    private var held: [InboxEntry]?

    @ObservationIgnored private let inbox: InboxModel
    @ObservationIgnored private let relationships: Relationships
    @ObservationIgnored private let debounce = Debouncer(delay: .milliseconds(180))

    init(inbox: InboxModel, relationships: Relationships) {
        self.inbox = inbox
        self.relationships = relationships
    }

    var place: InboxModel.Place { .filter(filter) }
    var isSearching: Bool { !query.allSatisfy(\.isWhitespace) }

    // MARK: Rows

    /// What to draw, and whether newer rows wait above.
    var rows: (shown: [InboxEntry], hasNews: Bool) {
        let fresh = inbox.rows(place)
        if isSearching {
            let name = tr("inbox.row.anonymous")
            return (fresh.filter { InboxSearch.matches($0, query, anonymousName: name) }, false)
        }
        guard let held else { return (fresh, false) }
        let still = InboxHold.apply(held, fresh: fresh)
        return (still.rows, still.hasNews)
    }

    func leftTop() { if held == nil { held = inbox.rows(place) } }
    func reachedTop() { held = nil }

    func loadMore() async {
        guard !isLoadingMore else { return wasAskedAgain = true }
        let place = place, before = inbox.readCount(place)
        (isLoadingMore, wasAskedAgain) = (true, false)
        await inbox.loadMore(place)
        isLoadingMore = false
        // Another chip may have been chosen, and its end asked while this one was loading.
        if inbox.readCount(place) != before || wasAskedAgain { round += 1 }
    }

    // MARK: People

    private func searchPeople() {
        let wanted = PeopleSearch.query(query)
        // The API searches from two letters on.
        guard wanted.count >= 2 else {
            debounce.cancel()
            people = []
            return
        }
        debounce { [weak self] in await self?.findPeople(wanted) }
    }

    /// An addition to the results, so a failure only means that it stays away.
    private func findPeople(_ wanted: String) async {
        await relationships.loadBlocked()
        guard let found = try? await inbox.api.users.search(wanted), wanted == PeopleSearch.query(query) else { return }
        people = PeopleSearch.ranked(found, for: wanted, viewer: inbox.me) { relationships.follow($0.id, loaded: $0.follow) == .following }
            .filter { !relationships.isBlocked($0.id) }
    }

    /// The ones without a chat among the rows.
    func people(besides rows: [InboxEntry]) -> [Author] {
        guard isSearching else { return [] }
        let known = Set(rows.compactMap { entry in
            if case .direct(let chat) = entry.content { chat.peer.id } else { nil }
        })
        return Array(people.filter { !known.contains($0.id) }.prefix(5))
    }
}
