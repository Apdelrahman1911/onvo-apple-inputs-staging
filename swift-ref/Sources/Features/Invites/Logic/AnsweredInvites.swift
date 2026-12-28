import Foundation

/// An invitation this person answered with "I'm in". Enough to tell them later that the
/// room is open, without asking for the notifications, which would mark those as seen.
struct AnsweredInvite: Codable, Hashable, Identifiable, Sendable {
    struct Host: Codable, Hashable, Sendable {
        let name: String
        let avatar: String?
    }

    private let place: String
    private let number: String
    let game: String
    let title: String
    var host: Host?
    let ends: Date

    var id: InviteSource { place == "story" ? .story(number) : .message(number) }

    /// Nothing holds an invitation for longer than a day.
    init(_ source: InviteSource, game: String, title: String, host: Host? = nil, postedAt: Date? = nil, now: Date = .now) {
        switch source {
        case .message(let id): (place, number) = ("message", id)
        case .story(let id): (place, number) = ("story", id)
        }
        self.game = game
        self.title = title
        self.host = host
        ends = min(postedAt ?? now, now).addingTimeInterval(RoomInvite.lifetime)
    }
}

/// The answered invitations of one account on this device, newest first.
struct AnsweredInvites: Codable, Equatable, Sendable {
    static let limit = 20

    let account: String
    private(set) var items: [AnsweredInvite] = []

    init(account: String) { self.account = account }

    mutating func add(_ item: AnsweredInvite) {
        items.removeAll { $0.id == item.id }
        items.insert(item, at: 0)
        items = Array(items.prefix(Self.limit))
    }

    /// Returns the entry, so that its news is told only once.
    @discardableResult
    mutating func take(_ source: InviteSource) -> AnsweredInvite? {
        guard let index = items.firstIndex(where: { $0.id == source }) else { return nil }
        return items.remove(at: index)
    }

    mutating func dropEnded(now: Date = .now) { items.removeAll { $0.ends <= now } }
}

/// Where the answered invitations survive a restart. One account at a time: the next one
/// replaces them, and signing out removes them.
struct AnsweredInvitesFile: @unchecked Sendable {
    private static let key = "onvo_answered_invites"
    private let defaults: UserDefaults

    init(_ defaults: UserDefaults = .standard) { self.defaults = defaults }

    func read(account: String) -> AnsweredInvites {
        guard let data = defaults.data(forKey: Self.key),
              let saved = try? JSONDecoder().decode(AnsweredInvites.self, from: data), saved.account == account
        else { return AnsweredInvites(account: account) }
        return saved
    }

    func write(_ invites: AnsweredInvites) {
        guard !invites.items.isEmpty else { return clear() }
        defaults.set(try? JSONEncoder().encode(invites), forKey: Self.key)
    }

    func clear() { defaults.removeObject(forKey: Self.key) }
}
