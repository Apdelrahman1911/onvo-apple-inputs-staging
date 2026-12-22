import Foundation

/// The API's stable error codes (`{ error: { code, message, details } }`).
/// Switch on `code`, not just HTTP status — 401 covers both `unauthorized`
/// and `token_expired`; 403 covers both `forbidden` and `suspended`.
enum APIErrorCode: String, Sendable {
    case invalidRequest = "invalid_request"        // 400
    case validationFailed = "validation_failed"    // 422
    case unauthorized                              // 401
    case tokenExpired = "token_expired"            // 401
    case forbidden                                 // 403
    case suspended                                 // 403
    case notFound = "not_found"                    // 404
    case conflict                                  // 409
    case rateLimited = "rate_limited"              // 429
    case regionBlocked = "region_blocked"          // 451
    case serviceUnavailable = "service_unavailable" // 503
    case internalError = "internal_error"          // 500
    case unknown
}

/// Thrown by `APIClient` on any non-2xx / error-envelope response, or on a
/// transport/decoding failure.
struct APIError: Error, LocalizedError, Sendable {
    let httpStatus: Int
    let code: APIErrorCode
    let rawCode: String
    let message: String
    let details: [String: AnyCodableValue]?

    var errorDescription: String? { message }

    init(httpStatus: Int, rawCode: String, message: String, details: [String: AnyCodableValue]? = nil) {
        self.httpStatus = httpStatus
        self.rawCode = rawCode
        self.code = APIErrorCode(rawValue: rawCode) ?? .unknown
        self.message = message
        self.details = details
    }

    /// The server signals a recoverable, expired access token via either
    /// `code == token_expired` or `details.refresh == true` (also set on an
    /// invalidated session). An anon-token-on-a-real-route 401 does NOT set it.
    var shouldAttemptRefresh: Bool {
        if code == .tokenExpired { return true }
        if case .bool(true)? = details?["refresh"] { return true }
        return false
    }

    /// The account is gone/suspended — a hard logout, never refreshable.
    var isSuspended: Bool { code == .suspended }

    /// Convenience constructors for client-side failures.
    static func transport(_ underlying: Error) -> APIError {
        APIError(httpStatus: 0, rawCode: "network_error",
                 message: underlying.localizedDescription)
    }
    static func decoding(_ underlying: Error) -> APIError {
        APIError(httpStatus: 0, rawCode: "decoding_error",
                 message: "Could not read the server response. \(underlying.localizedDescription)")
    }
}
