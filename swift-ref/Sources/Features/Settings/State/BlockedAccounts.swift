import Foundation
import Observation

/// The people, and the anonymous senders, that can not reach this account.
@MainActor @Observable
final class BlockedAccounts {
    private(set) var state: LoadState<[BlockedRow]> = .idle
    @ObservationIgnored private let api: OnvoAPI
    /// Answers to questions from before the last change are not shown.
    @ObservationIgnored private var revision = 0

    init(api: OnvoAPI) { self.api = api }

    func load() async {
        let asked = revision
        state.begin()
        do {
            let rows = try await api.settings.blocked()
            if asked == revision { state.finish(.success(rows)) }
        } catch {
            if asked == revision { state.finish(.failure(error)) }
        }
    }

    /// Somebody who is not on the list anymore is what was asked for.
    func unblock(_ row: BlockedRow) async throws {
        guard let rows = state.value, let place = rows.firstIndex(of: row) else { return }
        revision += 1
        state = .loaded(rows.filter { $0.id != row.id })
        defer { revision += 1 }
        do {
            try await removing { try await api.settings.unblock(id: row.id) }
            // A list that was read in the meantime can still have it.
            if let rows = state.value { state = .loaded(rows.filter { $0.id != row.id }) }
        } catch {
            var back = state.value ?? []
            if !back.contains(where: { $0.id == row.id }) { back.insert(row, at: min(place, back.count)) }
            state = .loaded(back)
            throw error
        }
    }
}
