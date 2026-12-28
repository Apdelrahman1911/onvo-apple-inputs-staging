import Foundation

/// A refusal from the play service or from the client's own checks. `code` uses the
/// same words as the JavaScript SDK, so games and screens can rely on them.
public struct PlayError: Error, Sendable, Equatable {
    public let code: String
    /// HTTP status, when the answer came from the service.
    public let status: Int?
    public let retryAfter: Duration?
    /// Place in line, for `room_queued`.
    public let queuePosition: Int?

    public init(_ code: String, status: Int? = nil, retryAfter: Duration? = nil, queuePosition: Int? = nil) {
        self.code = code
        self.status = status
        self.retryAfter = retryAfter
        self.queuePosition = queuePosition
    }

    public static let cancelled = PlayError("cancelled")
    public static let offline = PlayError("offline")
    public static let timeout = PlayError("timeout")
    public static let sessionChanged = PlayError("session_changed")
    public static let validationFailed = PlayError("validation_failed")
    /// The room went on with another game.
    public static let gameChanged = PlayError("game_changed")
}
