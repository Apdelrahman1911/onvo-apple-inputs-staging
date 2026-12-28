import Foundation

/// Why nobody can write in a chat right now. Reading, copying and unsending stay possible.
///
/// There is no case for a block by the other side: the server does not tell, and neither does
/// the app.
enum ChatLock: Equatable, Sendable {
    /// Everybody else left the group.
    case alone(canAdd: Bool)
    /// The viewer blocked this person.
    case blocked
    case mustFollow
    case mustBeFollowed
    /// The person takes no messages, or the account is gone.
    case closed

    static func group(_ group: ChatGroup, viewer: String?) -> ChatLock? {
        group.members.count > 1 ? nil : .alone(canAdd: group.ownerId == viewer)
    }

    static func direct(_ state: DirectThreadPage.State, isBlocked: Bool, isGone: Bool) -> ChatLock? {
        if isBlocked || state.restriction == .blocking { return .blocked }
        if isGone || state.peerUnavailable { return .closed }
        switch state.restriction {
        case nil: return nil
        case .followers: return .mustFollow
        case .following: return .mustBeFollowed
        default: return .closed
        }
    }
}
