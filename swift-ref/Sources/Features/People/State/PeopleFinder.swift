import Foundation
import Observation

/// A search that never shows the answer to an older text.
@MainActor @Observable
final class PeopleFinder {
    typealias Search = @MainActor (_ query: String, _ limit: Int) async throws -> [Author]

    /// What the results on screen belong to. Nil before the first search.
    private(set) var results: [Author]?
    private(set) var error: APIError?
    /// The results are of an older text.
    private(set) var isSearching = false
    private(set) var query = ""

    @ObservationIgnored private let search: Search
    @ObservationIgnored private let waits: Debouncer

    init(delay: Duration = .milliseconds(250), search: @escaping Search) {
        self.search = search
        waits = Debouncer(delay: delay)
    }

    func typed(_ text: String) {
        let next = PeopleSearch.query(text)
        guard next != query else { return }
        query = next
        error = nil
        guard !next.isEmpty else {
            waits.cancel()
            results = nil
            isSearching = false
            return
        }
        isSearching = true
        waits { [weak self] in await self?.find(next) }
    }

    func retry() {
        guard !query.isEmpty else { return }
        error = nil
        isSearching = true
        let query = query
        waits { [weak self] in await self?.find(query) }
    }

    private func find(_ text: String) async {
        do {
            let people = try await search(text, PeopleSearch.limit)
            guard text == query else { return }
            results = people
        } catch {
            guard text == query, let shown = APIError.shown(error) else { return }
            self.error = shown
            results = nil
        }
        isSearching = false
    }
}
