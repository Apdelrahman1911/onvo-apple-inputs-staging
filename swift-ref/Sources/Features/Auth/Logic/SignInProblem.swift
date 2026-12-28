import Foundation

/// One question of the sign-in.
enum SignInStep: Hashable, Sendable {
    case identifier, password
    // A new account, in this order.
    case username, name, newPassword, code
    // A forgotten password.
    case recover, recoverCode
    /// Another name than the one the server chose after Google, Apple or X.
    case handle

    static let registration: [SignInStep] = [.username, .name, .newPassword, .code]
}

/// Why a step can not go on. The text stands under its field.
enum SignInProblem: Equatable, Sendable {
    case empty, identifierMissing
    case unknownAccount(String)
    case login(LoginFailure)
    case usernameInvalid, usernameTaken, nameInvalid, emailInvalid, emailTaken, passwordShort, passwordsDiffer
    case codeWrong, codeIncomplete, codeNotSent
    case limited, offline, unreachable
    /// Asked too often, and the server says for how long.
    case wait(minutes: Int)
    /// No mail can be sent at the moment.
    case mailDown
    /// The server refused for a reason that this step can not know.
    case refused

    init(_ failure: RegistrationFailure) {
        self = switch failure {
        case .usernameInvalid: .usernameInvalid
        case .usernameTaken: .usernameTaken
        case .emailInvalid: .emailInvalid
        case .emailTaken: .emailTaken
        case .passwordInvalid: .passwordShort
        case .nameInvalid: .nameInvalid
        case .mailDown: .mailDown
        case .limited: .limited
        case .offline: .offline
        case .other: .refused
        }
    }

    /// For requests that can only fail on the way.
    init(_ error: APIError) {
        if let wait = error.retryAfter {
            self = .wait(minutes: max(1, Int((wait / 60).rounded(.up))))
        } else if error.code == .rateLimited {
            self = .limited
        } else {
            self = error.isOffline ? .offline : .unreachable
        }
    }

    /// For requests that send a mail.
    init(mail error: APIError) {
        self.init(error)
        if error.isMailDown { self = .mailDown } else if self == .unreachable { self = .codeNotSent }
    }
}

/// A problem belongs to the text it was about. Changing the text makes it go away.
struct Complaint: Equatable, Sendable {
    let problem: SignInProblem
    let text: String
}

/// Failures of Google, Apple and X. They have no field, so they are shown as a message.
enum ProviderFailure: Error, Equatable, Sendable {
    case unavailable, notStarted, refused, apple, suspended, limited, offline

    enum Stage: Sendable { case start, callback, exchange }

    /// Nil when the person stopped it on the page of the provider.
    init?(_ error: APIError, provider: SignInProvider, stage: Stage) {
        if error.code == .suspended { self = .suspended; return }
        if error.code == .rateLimited { self = .limited; return }
        if error.isOffline { self = .offline; return }
        switch stage {
        case .start: self = error.code == .serviceUnavailable ? .unavailable : .notStarted
        case .callback:
            if ["access_denied", "user_cancelled_authorize", "user_cancelled_login"].contains(error.rawCode) { return nil }
            self = .refused
        case .exchange:
            if error.code == .serviceUnavailable { self = .unavailable } else { self = provider == .apple ? .apple : .refused }
        }
    }
}
