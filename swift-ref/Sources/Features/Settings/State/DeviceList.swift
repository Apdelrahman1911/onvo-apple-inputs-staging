import Foundation
import Observation

/// The places where this account is signed in.
@MainActor @Observable
final class DeviceList {
    private(set) var state: LoadState<[DeviceRow]> = .idle
    @ObservationIgnored private let api: OnvoAPI
    /// Answers to questions from before the last change are not shown.
    @ObservationIgnored private var revision = 0

    init(api: OnvoAPI) { self.api = api }

    var current: DeviceRow? { state.value?.first(where: \.isCurrent) }
    /// The one used last comes first.
    var others: [DeviceRow] {
        (state.value ?? []).filter { !$0.isCurrent }.sorted { Self.moment($0) > Self.moment($1) }
    }

    private static func moment(_ row: DeviceRow) -> Date {
        (row.lastSeenAt ?? row.createdAt).flatMap(RelativeTime.date(from:)) ?? .distantPast
    }

    /// - Parameter register: adds this device when the server does not know it yet.
    func load(register: () async -> Void) async {
        let asked = revision
        state.begin()
        do {
            var rows = try await api.devices.list()
            if !rows.contains(where: \.isCurrent) {
                await register()
                rows = try await api.devices.list()
            }
            if asked == revision { state.finish(.success(rows)) }
        } catch {
            if asked == revision { state.finish(.failure(error)) }
        }
    }

    /// The row leaves at once and comes back when the server refuses.
    func signOut(_ row: DeviceRow) async throws {
        guard let rows = state.value, let place = rows.firstIndex(of: row) else { return }
        revision += 1
        state = .loaded(rows.filter { $0.id != row.id })
        defer { revision += 1 }
        do {
            try await removing { try await api.devices.revoke(id: row.id) }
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
