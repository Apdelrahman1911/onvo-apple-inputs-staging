import Foundation

/// A daily window of `settings/schedules`. The server keeps the times in UTC.
struct DailySchedule: Sendable, Identifiable, Equatable {
    enum Kind: String, Sendable, CaseIterable {
        /// No push messages.
        case quiet = "quiet_hours"
        /// New questions go to the archive.
        case archive = "auto_archive"
    }

    let id: String
    let type: String
    let startsAt: String?
    let endsAt: String?

    var kind: Kind? { Kind(rawValue: type) }

    /// Start and end on the clock of this device. The window runs into the next day when the
    /// start is later than the end here. In UTC that can be different.
    func local(offset: Int) -> (start: ClockTime, end: ClockTime)? {
        guard let start = ClockTime(wire: startsAt), let end = ClockTime(wire: endsAt) else { return nil }
        return (start.local(offset: offset), end.local(offset: offset))
    }
}

extension DailySchedule: Decodable {
    private enum CodingKeys: String, CodingKey { case id, type, startsAt, endsAt }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeFlexibleID(forKey: .id)
        type = c.read(.type, or: "")
        startsAt = c.read(.startsAt)
        endsAt = c.read(.endsAt)
    }
}

/// A time of day in whole minutes after midnight.
struct ClockTime: Hashable, Sendable {
    let minutes: Int

    init(minutes: Int) { self.minutes = ((minutes % 1440) + 1440) % 1440 }

    /// "HH:mm", with or without seconds.
    init?(wire: String?) {
        let parts = (wire ?? "").split(separator: ":").compactMap { Int($0) }
        guard parts.count >= 2, (0..<24).contains(parts[0]), (0..<60).contains(parts[1]) else { return nil }
        self.init(minutes: parts[0] * 60 + parts[1])
    }

    var wire: String { String(format: "%02d:%02d", minutes / 60, minutes % 60) }

    /// `offset` is `TimeZone.offsetMinutes(at:)`.
    func local(offset: Int) -> ClockTime { ClockTime(minutes: minutes + offset) }
    func utc(offset: Int) -> ClockTime { ClockTime(minutes: minutes - offset) }
}

extension TimeZone {
    /// Minutes east of UTC on that day. India is 330, Nepal 345.
    func offsetMinutes(at date: Date) -> Int { secondsFromGMT(for: date) / 60 }
}
