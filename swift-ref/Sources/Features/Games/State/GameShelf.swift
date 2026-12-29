import Foundation
import Observation

/// A short row of games above the grid. When it can not be loaded the Store simply goes without.
@MainActor @Observable
final class GameShelf {
    private(set) var games: [Game] = []
    /// The server has answered. Until then every visit asks again.
    private(set) var isSettled = false
    /// Older servers can lack a shelf. An empty successful page is still authoritative.
    private(set) var isUnavailable = false
    @ObservationIgnored private let source: PageSource<Game>
    /// Only the answer to the last question counts.
    @ObservationIgnored private var turn = 0

    init(_ source: PageSource<Game>) { self.source = source }

    func load() async {
        turn += 1
        let current = turn
        if games.isEmpty, let saved = await source.cached(), current == turn { games = saved.items }
        let fresh: ListPage<Game>
        do {
            fresh = try await source.load(nil)
        } catch {
            if current == turn, let error = error as? APIError, [404, 405].contains(error.httpStatus) {
                isUnavailable = true
                isSettled = false
            }
            return
        }
        guard current == turn else { return }
        isUnavailable = false
        if fresh.items != games { games = fresh.items }
        isSettled = fresh.failure == nil
    }

    /// Only numbers and pictures. The order stays until the next visit.
    func update() async {
        let current = turn
        guard !games.isEmpty, let fresh = try? await source.load(nil).items, current == turn else { return }
        let known = Dictionary(fresh.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let next = games.map { known[$0.id] ?? $0 }
        if next != games { games = next }
    }

    func keep(_ rows: [Game]) { games = rows }

    func clear() {
        turn += 1
        games = []
        isSettled = false
        isUnavailable = false
    }
}
