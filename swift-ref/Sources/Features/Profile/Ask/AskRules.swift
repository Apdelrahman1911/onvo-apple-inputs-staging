import Foundation

/// What a question may be, and why one was not delivered.
enum AskRules {
    /// The server takes 5000. More than this is no longer a question.
    static let limit = 500
    /// The counter stays away until it matters.
    static let warnsAt = 50

    static func cut(_ text: String) -> String {
        guard text.count > limit else { return text }
        return String(text.prefix(limit))
    }

    static func remaining(_ text: String) -> Int? {
        let left = limit - text.count
        return left <= warnsAt ? max(left, 0) : nil
    }

    static func body(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
}

enum AskProblem: Equatable, Sendable {
    case content, closed, unavailable, limited, photo, other

    init(_ error: APIError) {
        switch error.httpStatus {
        case 400, 422: self = .content
        case 403: self = .closed
        case 404: self = .unavailable
        case 429: self = .limited
        default: self = .other
        }
    }

    var key: String {
        switch self {
        case .content: "ask.box.error.content"
        case .closed: "ask.box.error.closed"
        case .unavailable: "ask.box.error.unavailable"
        case .limited: "ask.box.error.limited"
        case .photo: "settings.profileForm.uploadError"
        case .other: "publicAsk.error"
        }
    }
}
