import Foundation
import Observation

/// Quiet hours, or the hours of the automatic archive. Shown and edited on the clock of this
/// device, kept in UTC by the server.
@MainActor @Observable
final class ScheduleList {
    struct Hours: Hashable {
        var start: ClockTime
        var end: ClockTime

        static let suggested = Hours(start: ClockTime(minutes: 22 * 60), end: ClockTime(minutes: 7 * 60))
        var endsNextDay: Bool { end.minutes < start.minutes }
    }

    enum Problem: Equatable { case same, duplicate }

    private(set) var state: LoadState<[DailySchedule]> = .idle
    let kind: DailySchedule.Kind
    @ObservationIgnored private let api: OnvoAPI
    /// Answers to questions from before the last change are not shown.
    @ObservationIgnored private var revision = 0
    @ObservationIgnored private let offset: () -> Int

    init(_ kind: DailySchedule.Kind, api: OnvoAPI, offset: @escaping () -> Int = { TimeZone.current.offsetMinutes(at: Date()) }) {
        self.kind = kind
        self.api = api
        self.offset = offset
    }

    /// In the order of the day.
    var rows: [(id: String, hours: Hours)] {
        (state.value ?? []).compactMap { row in hours(of: row).map { (row.id, $0) } }
            .sorted { ($0.hours.start.minutes, $0.hours.end.minutes) < ($1.hours.start.minutes, $1.hours.end.minutes) }
    }

    private func hours(of row: DailySchedule) -> Hours? {
        row.local(offset: offset()).map { Hours(start: $0.start, end: $0.end) }
    }

    func load() async {
        let asked = revision
        state.begin()
        do {
            let kind = kind
            let rows = try await api.settings.schedules().filter { $0.kind == kind }
            if asked == revision { state.finish(.success(rows)) }
        } catch {
            if asked == revision { state.finish(.failure(error)) }
        }
    }

    /// The server takes both, so the app has to look.
    func problem(_ hours: Hours) -> Problem? {
        if hours.start == hours.end { return .same }
        return rows.contains { $0.hours == hours } ? .duplicate : nil
    }

    func add(_ hours: Hours) async throws {
        let (start, end) = (hours.start.utc(offset: offset()), hours.end.utc(offset: offset()))
        let id = try await api.settings.addSchedule(kind: kind, start: start, end: end)
        revision += 1
        // It can be in a list that was read while it was saved.
        guard let rows = state.value?.filter({ $0.id != id }) else { return }
        state = .loaded(rows + [DailySchedule(id: id, type: kind.rawValue, startsAt: start.wire, endsAt: end.wire)])
    }

    func remove(id: String) async throws {
        guard let rows = state.value, let place = rows.firstIndex(where: { $0.id == id }) else { return }
        let row = rows[place]
        revision += 1
        state = .loaded(rows.filter { $0.id != id })
        defer { revision += 1 }
        do {
            try await removing { try await api.settings.removeSchedule(id: id) }
            // A list that was read in the meantime can still have it.
            if let rows = state.value { state = .loaded(rows.filter { $0.id != id }) }
        } catch {
            var back = state.value ?? []
            if !back.contains(where: { $0.id == id }) { back.insert(row, at: min(place, back.count)) }
            state = .loaded(back)
            throw error
        }
    }
}
