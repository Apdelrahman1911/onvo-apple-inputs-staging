import Foundation

/// The one person an invitation went to, for the card in the chat with them.
struct InviteGuest: Equatable, Sendable {
    let name: String
    let username: String
    let sentAt: Date
    /// They wrote something after it.
    let hasAnswered: Bool
}

/// Whether somebody who was invited is there. Nobody has to press anything for it: the room itself
/// says who is in it, and before there is a room an answer in the chat ends the wait.
enum InviteWait: Equatable, Sendable {
    case waiting, joined

    /// - Parameter inside: the usernames of those who show themselves in the room.
    static func resolve(_ guest: InviteGuest, label: GameCardState.Label, inside: [String], now: Date) -> InviteWait? {
        switch label {
        case .roomInvite:
            if has(guest.username, in: inside) { return .joined }
            return guest.hasAnswered ? nil : .waiting
        case .playInvite:
            return guest.hasAnswered || now >= guest.sentAt.addingTimeInterval(RoomInvite.lifetime) ? nil : .waiting
        case .none, .inviteEnded, .roomEnded, .unavailable:
            return nil
        }
    }

    static func has(_ username: String, in inside: [String]) -> Bool {
        !username.isEmpty && inside.contains { $0.caseInsensitiveCompare(username) == .orderedSame }
    }
}

/// How somebody stands to what a share sheet sends.
enum RecipientStanding: Equatable, Sendable {
    case sending, sent, failed
    /// Invited, and not there yet.
    case waiting
    /// In the room.
    case joined

    init?(_ progress: RecipientsModel.Progress?, isInvitation: Bool, wasAsked: Bool = false, isInside: Bool = false) {
        if isInside { self = .joined; return }
        switch progress {
        case .sending: self = .sending
        case .failed: self = .failed
        case .sent: self = isInvitation ? .waiting : .sent
        case nil:
            guard wasAsked else { return nil }
            self = .waiting
        }
    }

    /// Nothing is left to send. A tap leads to the chat.
    var isDone: Bool { self == .sent || self == .waiting || self == .joined }
}
