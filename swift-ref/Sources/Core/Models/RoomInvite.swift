import Foundation

/// Where an invitation was posted. Only the first message of a post and a story can hold one.
enum InviteSource: Hashable, Sendable {
    case message(String)
    case story(String)

    var path: String {
        switch self {
        case .message(let id): "game-invites/message/\(id)"
        case .story(let id): "game-invites/story/\(id)"
        }
    }
}

/// How an invitation stands right now. In a post it ends after a day, and everywhere when
/// the game gets a new release. The server then answers 404.
struct RoomInvite: Decodable, Sendable, Hashable {
    /// The viewer said they want to play.
    var interested: Bool
    var count: Int
    /// The viewer sent the invitation.
    let owner: Bool
    /// False when it has a room that nobody can enter: locked, full, private or gone.
    let available: Bool
    /// A public room with a free seat.
    let roomId: String?
    /// The game that room plays, when its host picked another one since the invitation.
    var currentGame: String?

    static let lifetime: TimeInterval = 24 * 60 * 60

    /// Nobody opened a room yet, so people can say that they want to play.
    var collectsInterest: Bool { available && roomId == nil }

    mutating func setInterested(_ value: Bool) {
        guard value != interested else { return }
        interested = value
        count = max(0, count + (value ? 1 : -1))
    }
}
