import Foundation
import Observation

/// Finds people for a new message or a group: recent ones, suggestions, and a search.
@MainActor @Observable
final class PeoplePickerModel {
    var query = "" { didSet { if query != oldValue { changed() } } }
    private(set) var suggested = LoadState<[Author]>.idle
    /// Nil while nobody searches.
    private(set) var found: LoadState<[Author]>?
    private(set) var isSearching = false

    @ObservationIgnored private let inbox: InboxModel
    @ObservationIgnored private let relationships: Relationships
    @ObservationIgnored private let hidden: Set<String>
    @ObservationIgnored private let debounce = Debouncer(delay: .milliseconds(180))

    /// - Parameter hidden: people who are in the group already.
    init(inbox: InboxModel, relationships: Relationships, hidden: Set<String> = []) {
        self.inbox = inbox
        self.relationships = relationships
        self.hidden = hidden
    }

    /// The people of the direct chats, the latest first.
    var recent: [Author] { offered(inbox.recentPeople) }

    var others: [Author] {
        let known = Set(recent.map(\.id))
        return offered(suggested.value ?? []).filter { !known.contains($0.id) }
    }

    func start() async {
        async let blocked: Void = relationships.loadBlocked()
        async let chats: Void = inbox.direct.load()
        if suggested.value == nil {
            suggested.begin()
            let api = inbox.api
            let answer: Result<[Author], any Error>
            do { answer = .success(try await api.users.suggested(limit: 20)) } catch { answer = .failure(error) }
            suggested.finish(answer)
        }
        _ = await (blocked, chats)
    }

    func retry() async {
        if found == nil { await start() } else { await find(PeopleSearch.query(query)) }
    }

    private func offered(_ people: [Author]) -> [Author] {
        people.filter { $0.id != inbox.me && !$0.isGuest && !hidden.contains($0.id) && !relationships.isBlocked($0.id) }
    }

    private func changed() {
        let wanted = PeopleSearch.query(query)
        guard !wanted.isEmpty else {
            debounce.cancel()
            (found, isSearching) = (nil, false)
            return
        }
        // People of the chats are here already, so they do not wait for the server.
        let known = PeopleSearch.filtered(recent, by: wanted)
        isSearching = true
        // The last results stay until the next ones are there, or the list would blink with each letter.
        if !known.isEmpty { found = .loaded(known) } else if found?.value?.isEmpty != false { found = .loading }
        debounce { [weak self] in await self?.find(wanted) }
    }

    private func find(_ wanted: String) async {
        let known = PeopleSearch.filtered(recent, by: wanted)
        do {
            // The API searches from two letters on.
            let people = wanted.count < 2 ? [] : try await inbox.api.users.search(wanted)
            guard wanted == PeopleSearch.query(query) else { return }
            var seen = Set<String>()
            let ranked = PeopleSearch.ranked(offered(known + people), for: wanted, viewer: inbox.me) {
                relationships.follow($0.id, loaded: $0.follow) == .following
            }
            found = .loaded(ranked.filter { seen.insert($0.id).inserted })
        } catch {
            guard wanted == PeopleSearch.query(query), let error = APIError.shown(error) else { return }
            if known.isEmpty { found = .failed(error) }
        }
        isSearching = false
    }
}
