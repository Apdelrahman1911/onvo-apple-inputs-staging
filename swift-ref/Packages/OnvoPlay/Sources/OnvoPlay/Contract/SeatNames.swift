/// What a game may call the people in it. A game gets the finished text and never the profile
/// behind it. The rules are `name` in packages/onvo/player/controllers/people.js.
public struct SeatNames: Sendable, Equatable {
    /// Names of public profiles, by seat.
    public var profiles: [String: String]
    /// The own profile's name. It counts only while the player plays openly.
    public var own: String?

    /// For seats without a name. `{code}` is the end of the seat's ID.
    public var player = "Player {code}"
    public var guest = "Guest {code}"
    public var anonymous = "Anonymous {code}"

    public init(profiles: [String: String] = [:], own: String? = nil) {
        self.profiles = profiles
        self.own = own
    }

    func name(of member: RoomMember, isSelf: Bool) -> String {
        if let nickname = member.nickname { return nickname }
        if member.anonymous == true { return Self.fill(anonymous, member.id) }
        if member.guest { return Self.fill(guest, member.id) }
        return profiles[member.id] ?? (isSelf ? own : nil) ?? Self.fill(player, member.id)
    }

    /// Alone there are no members, only how the player showed up last.
    func name(ofSolo seat: String, isOpen: Bool, nickname: String?) -> String {
        (isOpen ? own : nickname) ?? Self.fill(player, seat)
    }

    private static func fill(_ text: String, _ seat: String) -> String {
        guard let place = text.firstRange(of: "{code}") else { return text }
        return text.replacingCharacters(in: place, with: seat.suffix(4).uppercased())
    }
}

public extension RoomPerson {
    /// The display name, or the username without one.
    var name: String { displayName.flatMap { $0.isEmpty ? nil : $0 } ?? username }
}
