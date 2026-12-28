import Foundation

enum SignInProvider: String, Sendable, CaseIterable {
    case google, apple, twitter

    var name: String {
        switch self {
        case .google: "Google"
        case .apple: "Apple"
        case .twitter: "X"
        }
    }
}

/// `POST auth/reset/submit` accepts one of these.
enum ResetProof: Sendable, Equatable {
    case token(String)
    case code(String, identifier: String?)
}

/// Kept in the Keychain so a force quit does not lose a sign-up.
struct PendingRegistration: Codable, Sendable, Equatable {
    let token: String
    let email: String
    let expiresAt: Date
}

extension APIError {
    var isOffline: Bool { httpStatus == 0 && rawCode == "network_error" }
    /// The server could not hand a mail to its mail provider. Nothing was sent.
    var isMailDown: Bool { code == .serviceUnavailable }
    /// How long to wait after too many requests. Nil when the server does not say.
    var retryAfter: TimeInterval? {
        guard code == .rateLimited, let wait = details?["retryAfterMs"]?.int, wait > 0 else { return nil }
        return TimeInterval(wait) / 1000
    }
    /// Schema failures name the field: "/username", "/email", "/password".
    var field: String? { details?["path"]?.string }
}

enum LoginFailure: Equatable, Sendable {
    case wrongPassword
    case useProvider([SignInProvider], canReset: Bool)
    case noCredentials
    case suspended, limited, offline, other

    init(_ error: APIError) {
        let reason = error.details?["reason"]?.string
        switch error.code {
        case .rateLimited: self = .limited
        case .suspended: self = .suspended
        default:
            switch reason {
            case "invalid_password": self = .wrongPassword
            case "oauth_only":
                let known = error.details?["providers"]?.array?.compactMap { $0.string.flatMap(SignInProvider.init) } ?? []
                self = .useProvider(known, canReset: error.details?["has_email"]?.bool ?? true)
            case "no_credentials": self = .noCredentials
            default: self = error.isOffline ? .offline : .other
            }
        }
    }
}

enum RegistrationFailure: Equatable, Sendable {
    case usernameInvalid, usernameTaken, emailInvalid, emailTaken, passwordInvalid, nameInvalid
    case mailDown, limited, offline, other

    init(_ error: APIError) {
        switch (error.code, error.field, error.message) {
        case (.rateLimited, _, _): self = .limited
        case (.serviceUnavailable, _, _): self = .mailDown
        case (.conflict, _, "Username taken"): self = .usernameTaken
        case (.conflict, _, "Email taken"): self = .emailTaken
        case (_, "/username", _), (_, _, "Invalid username"): self = .usernameInvalid
        case (_, "/email", _), (_, _, "Invalid email"): self = .emailInvalid
        case (_, "/password", _): self = .passwordInvalid
        case (_, "/display_name", _): self = .nameInvalid
        default: self = error.isOffline ? .offline : .other
        }
    }
}

enum CodeFailure: Equatable, Sendable {
    case wrong, expired, limited, offline, other
    /// Someone claimed the name or email while the code was on its way.
    case taken(RegistrationFailure)

    init(_ error: APIError) {
        if error.message.hasPrefix("Registration expired") { self = .expired }
        else if error.code == .rateLimited { self = .limited }
        else if error.code == .conflict || error.message == "Invalid username" { self = .taken(RegistrationFailure(error)) }
        else if error.httpStatus == 401 { self = .wrong }
        else { self = error.isOffline ? .offline : .other }
    }
}
