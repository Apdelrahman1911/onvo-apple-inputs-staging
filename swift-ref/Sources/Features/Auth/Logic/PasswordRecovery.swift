import Foundation
import Observation

/// A new password with the code or the link from a mail.
///
/// The server never says whether an account exists, and neither does this.
@MainActor @Observable
final class PasswordRecovery {
    enum Field: Hashable { case identifier, code, password, confirmation }

    var identifier = ""
    /// As it stands in the field, in two halves.
    var code = ""
    var password = ""
    var confirmation = ""

    private(set) var isBusy = false
    /// Whom the code was sent to. It can not be edited afterwards: a code used with another
    /// identifier is lost.
    private(set) var sentTo: String?
    /// The link was used before, is too old, or is none.
    private(set) var isLinkDead = false
    private(set) var isDone = false
    private var complaints: [Field: Complaint] = [:]

    @ObservationIgnored private let auth: AuthAPI
    /// From the address of a link. Then there is no code to type.
    @ObservationIgnored private let token: String?

    init(auth: AuthAPI, token: String? = nil) {
        self.auth = auth
        self.token = token
        if let token { isLinkDead = !(32...128).contains(token.count) }
    }

    func start(with identifier: String) {
        self.identifier = identifier
        clear()
    }

    private func clear() {
        code = ""
        password = ""
        confirmation = ""
        complaints = [:]
    }

    func problem(_ field: Field) -> SignInProblem? {
        guard let complaint = complaints[field], complaint.text == text(of: field) else { return nil }
        return complaint.problem
    }

    /// The code did not work, or a new one could not be sent. Another mail is the way on.
    var needsNewCode: Bool { problem(.code).map { $0 != .codeIncomplete } ?? false }

    private func text(of field: Field) -> String {
        switch field {
        case .identifier: identifier
        case .code: code
        case .password: password
        case .confirmation: confirmation
        }
    }

    private func complain(_ problem: SignInProblem, at field: Field) {
        complaints[field] = Complaint(problem: problem, text: text(of: field))
    }

    /// Asks for a mail. True when the code can be entered.
    func send() async -> Bool {
        guard !isBusy else { return false }
        let account = AuthRules.identifier(identifier)
        guard !account.isEmpty else {
            complain(.identifierMissing, at: .identifier)
            return false
        }
        identifier = account
        isBusy = true
        defer { isBusy = false }
        do {
            try await auth.requestReset(identifier: account)
            sentTo = account
            code = ""
            complaints = [:]
            return true
        } catch {
            if let error = APIError.shown(error) {
                let problem = SignInProblem(mail: error)
                complain(problem, at: .identifier)
                // The same request can come from the page with the code.
                complain(problem, at: .code)
            }
            return false
        }
    }

    /// Signs in with the password that was just made. Nil when that needs another try by hand.
    func signIn(with password: String) async -> TokenPair? {
        guard isDone, !isBusy, let sentTo else { return nil }
        isBusy = true
        defer { isBusy = false }
        return try? await auth.login(identifier: sentTo, password: password)
    }

    /// True when the new password counts. Every session of the account is over then.
    func submit() async -> Bool {
        guard !isBusy else { return false }
        let clean = RecoveryCode.clean(code)
        if token == nil, clean.count < RecoveryCode.length { complain(.codeIncomplete, at: .code) }
        if !AuthRules.isNewPassword(password) {
            complain(.passwordShort, at: .password)
        } else if password != confirmation {
            complain(.passwordsDiffer, at: .confirmation)
        }
        guard token != nil || clean.count == RecoveryCode.length, AuthRules.isNewPassword(password),
              password == confirmation else { return false }

        complaints = [:]
        isBusy = true
        defer { isBusy = false }
        do {
            try await auth.submitReset(token.map(ResetProof.token) ?? .code(clean, identifier: sentTo), newPassword: password)
            clear()
            isDone = true
            return true
        } catch {
            guard let error = APIError.shown(error) else { return false }
            if error.httpStatus == 401 {
                if token == nil { complain(.codeWrong, at: .code) } else { isLinkDead = true }
            } else if error.field == "/new_password" {
                complain(.passwordShort, at: .password)
            } else {
                complain(error.code == .rateLimited || error.isOffline ? SignInProblem(error) : .refused, at: .confirmation)
            }
            return false
        }
    }
}
