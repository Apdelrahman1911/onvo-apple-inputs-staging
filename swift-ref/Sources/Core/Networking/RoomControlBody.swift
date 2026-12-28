import Foundation
import OnvoPlay

/// A room command as `{"action": …}`, the form for hosts who are not in the room themselves.
struct RoomControlBody: Encodable {
    /// Being ready and choosing a voice channel only make sense with a seat in the room.
    struct NeedsSeat: Error {}

    private let command: RoomCommand

    init(_ command: RoomCommand) throws {
        switch command {
        case .ready, .selectVoice: throw NeedsSeat()
        default: self.command = command
        }
    }

    private enum BodyKeys: String, CodingKey { case action }
    private enum Keys: String, CodingKey {
        case type, value, countries, channels, request, member, medium, permissions, role, group
    }

    func encode(to encoder: Encoder) throws {
        var body = encoder.container(keyedBy: BodyKeys.self)
        var c = body.nestedContainer(keyedBy: Keys.self, forKey: .action)
        func action(_ type: String, member: String? = nil, _ value: Bool? = nil) throws {
            try c.encode(type, forKey: .type)
            try c.encodeIfPresent(member, forKey: .member)
            try c.encodeIfPresent(value, forKey: .value)
        }
        switch command {
        case .ready, .selectVoice: throw NeedsSeat()
        case .lock(let on): try action("lock", on)
        case .listed(let on): try action("listed", on)
        case .approval(let on): try action("approval", on)
        case .chatEnabled(let on): try action("chatPolicy", on)
        case .voiceEnabled(let on): try action("voicePolicy", on)
        case .countries(let codes):
            try action("countries")
            try c.encode(codes, forKey: .countries)
        case .channels(let channels):
            try action("channels")
            try c.encode(channels, forKey: .channels)
        case .decide(let request, let approve):
            try action("decide", approve)
            try c.encode(request, forKey: .request)
        case .mute(let member, let on, let medium):
            try action("mute", member: member, on)
            try c.encodeIfPresent(medium, forKey: .medium)
        case .moderator(let member, let on, let permissions):
            try action("moderator", member: member, on)
            try c.encodeIfPresent(permissions, forKey: .permissions)
        case .role(let member, let role):
            try action("role", member: member)
            // `null` takes the role away.
            try c.encode(role, forKey: .role)
        case .assign(let member, let group):
            try action("assign", member: member)
            // `null` takes the member out of the group.
            try c.encode(group, forKey: .group)
        case .kick(let member): try action("kick", member: member)
        case .ban(let member): try action("ban", member: member)
        case .unban(let member): try action("unban", member: member)
        case .transfer(let member): try action("transfer", member: member)
        case .end: try action("end")
        }
    }
}
