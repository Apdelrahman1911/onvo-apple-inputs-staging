import Foundation

/// Why an invitation did not get its room.
enum AttachProblem: Error, Equatable {
    /// Private, locked, full or closed. Another room can still work.
    case roomClosed
    /// The game has a new release, or the invitation is over. Only a new one helps.
    case outdated
    case failed

    /// The API uses one code for several reasons and only its message tells them apart.
    /// The message itself is never shown.
    init(_ error: any Error) {
        guard let error = error as? APIError else {
            self = .failed
            return
        }
        let message = error.message.lowercased()
        switch error.httpStatus {
        case 404: self = message.contains("invitation") ? .outdated : .roomClosed
        case 409 where message.contains("release"): self = .outdated
        case 409 where message.contains("room"): self = .roomClosed
        default: self = .failed
        }
    }
}
