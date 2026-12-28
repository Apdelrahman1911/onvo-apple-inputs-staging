import Foundation
import Observation

/// Keeps a registration that waits for its code, so that closing the app does not lose it.
protocol RegistrationVault: Sendable {
    func load() -> PendingRegistration?
    func save(_ registration: PendingRegistration?)
}

/// Signing in and creating an account by email, one question after the other.
///
/// Requests that end in a session return its tokens. The one who asked installs them, because
/// the screens close with it. Everything typed stays until the sheet is gone.
@MainActor @Observable
final class SignInFlow {
    static let codeLength = 6
    static let resendPause: TimeInterval = 60
    /// The server drops a registration with the fifth wrong code, but only tells with the sixth.
    static let codeAttempts = 5

    var path: [SignInStep] = []
    var identifier = ""
    var password = ""
    var username = ""
    var name = ""
    var newPassword = ""
    var code = ""

    private(set) var isBusy = false
    /// Another mail is on its way, which can take a while.
    private(set) var isResending = false
    /// The server did not say whether the account exists, because it was asked too often.
    private(set) var isUnsure = false
    /// A password was just replaced with a code from a mail.
    private(set) var hasRecovered = false
    /// The registration that waits for its code.
    private(set) var registration: PendingRegistration?
    private(set) var hasExpired = false
    private(set) var resendAt = Date.distantPast
    private var wrongCodes = 0
    private var complaints: [SignInStep: Complaint] = [:]

    /// The account a provider just made, while its owner looks at the name.
    var newcomer: Newcomer?
    let recovery: PasswordRecovery

    @ObservationIgnored private let auth: AuthAPI
    @ObservationIgnored private let vault: any RegistrationVault
    @ObservationIgnored private let now: () -> Date

    init(auth: AuthAPI, vault: any RegistrationVault, now: @escaping () -> Date = Date.init) {
        self.auth = auth
        self.vault = vault
        self.now = now
        recovery = PasswordRecovery(auth: auth)
    }

    // MARK: Problems

    /// What to say under the field of a step. Nil once the text has changed.
    func problem(_ step: SignInStep) -> SignInProblem? {
        guard let complaint = complaints[step], complaint.text == text(of: step) else { return nil }
        return complaint.problem
    }

    private func text(of step: SignInStep) -> String {
        switch step {
        case .identifier: identifier
        case .password: password
        case .username: username
        case .name: name
        case .newPassword: newPassword
        case .code: code
        case .recover, .recoverCode, .handle: ""
        }
    }

    private func complain(_ problem: SignInProblem, at step: SignInStep) {
        complaints[step] = Complaint(problem: problem, text: text(of: step))
    }

    /// Goes back to a step, or forward through the ones before it.
    private func go(to step: SignInStep) {
        let order = [.identifier] + SignInStep.registration
        if let place = path.firstIndex(of: step) {
            path = Array(path[...place])
        } else if let place = order.firstIndex(of: step) {
            path = Array(order[...place])
        } else {
            path.append(step)
        }
    }

    // MARK: Who it is

    var email: String { AuthRules.identifier(identifier) }

    func continueWithIdentifier() async {
        guard !isBusy else { return }
        let asked = email
        guard !asked.isEmpty else { return complain(.identifierMissing, at: .identifier) }
        identifier = asked
        complaints[.identifier] = nil
        let origin = path
        isBusy = true
        defer { isBusy = false }
        hasRecovered = false
        do {
            isUnsure = false
            let exists = try await auth.exists(identifier: asked)
            guard path == origin, email == asked else { return }
            if exists {
                path.append(.password)
            } else if AuthRules.isEmail(asked) {
                createAccount()
            } else {
                complain(.unknownAccount(asked), at: .identifier)
            }
        } catch {
            guard let error = APIError.shown(error), path == origin, email == asked else { return }
            guard error.code == .rateLimited else { return complain(SignInProblem(error), at: .identifier) }
            isUnsure = true
            path.append(.password)
        }
    }

    /// Offers a new account only where there is an address for it.
    var canCreateAccount: Bool { isUnsure && AuthRules.isEmail(email) }

    func createAccount() { go(to: .username) }

    func signIn() async -> TokenPair? {
        guard !isBusy else { return nil }
        guard !password.isEmpty else {
            complain(.empty, at: .password)
            return nil
        }
        complaints[.password] = nil
        isBusy = true
        defer { isBusy = false }
        do {
            return try await auth.login(identifier: email, password: password)
        } catch {
            if let error = APIError.shown(error) { complain(.login(LoginFailure(error)), at: .password) }
            return nil
        }
    }

    // MARK: A new account

    func continueWithUsername() async {
        guard !isBusy else { return }
        let wanted = AuthRules.identifier(username)
        username = wanted
        guard UsernameRules.isValid(wanted) else { return complain(.usernameInvalid, at: .username) }
        complaints[.username] = nil
        let origin = path
        isBusy = true
        defer { isBusy = false }
        do {
            let isTaken = try await auth.exists(identifier: wanted)
            guard path == origin, username == wanted else { return }
            if isTaken { return complain(.usernameTaken, at: .username) }
        } catch {
            guard let error = APIError.shown(error), path == origin, username == wanted else { return }
            // Asked too often. The next request says it anyway.
            guard error.code == .rateLimited else { return complain(SignInProblem(error), at: .username) }
        }
        go(to: .name)
    }

    var canUseName: Bool { name.trimmingCharacters(in: .whitespacesAndNewlines).apiLength <= AuthRules.nameLimit }

    func continueWithName() {
        guard canUseName else { return complain(.nameInvalid, at: .name) }
        go(to: .newPassword)
    }

    func skipName() {
        name = ""
        go(to: .newPassword)
    }

    /// Sends the code. The account starts to exist when it is entered. The mail can take many
    /// seconds, so somebody may have gone back to an earlier question when the answer comes.
    /// That page stays, and the code waits on the first one.
    func register() async {
        guard !isBusy else { return }
        guard AuthRules.isNewPassword(newPassword) else { return complain(.passwordShort, at: .newPassword) }
        complaints[.newPassword] = nil
        let origin = path
        isBusy = true
        defer { isBusy = false }
        do {
            let start = try await auth.registerStart(username: username, email: email, password: newPassword,
                                                     displayName: AuthRules.name(name))
            let waiting = PendingRegistration(token: start.regToken, email: start.email,
                                              expiresAt: now().addingTimeInterval(TimeInterval(start.expiresIn)))
            vault.save(waiting)
            expect(waiting)
            resendAt = now().addingTimeInterval(Self.resendPause)
            if path == origin { go(to: .code) }
        } catch {
            if let error = APIError.shown(error), path == origin { place(RegistrationFailure(error), otherwise: .newPassword) }
        }
    }

    private func expect(_ waiting: PendingRegistration) {
        registration = waiting
        hasExpired = false
        wrongCodes = 0
        code = ""
        complaints[.code] = nil
    }

    /// Shows a refusal at the question it is about.
    private func place(_ failure: RegistrationFailure, otherwise step: SignInStep) {
        let place: SignInStep = switch failure {
        case .usernameInvalid, .usernameTaken: .username
        case .emailInvalid, .emailTaken: .identifier
        case .nameInvalid: .name
        case .passwordInvalid: .newPassword
        case .mailDown, .limited, .offline, .other: step
        }
        go(to: place)
        complain(SignInProblem(failure), at: place)
    }

    // MARK: The code

    var isExpired: Bool { hasExpired || registration.map { $0.expiresAt <= now() } ?? true }

    /// Seconds until the code stops working, and until another mail can be sent.
    func secondsLeft(at date: Date) -> Int { Self.seconds(from: date, to: registration?.expiresAt) }
    func secondsToResend(at date: Date) -> Int { Self.seconds(from: date, to: resendAt) }

    private static func seconds(from date: Date, to end: Date?) -> Int {
        max(0, Int((end ?? date).timeIntervalSince(date).rounded(.up)))
    }

    func confirm() async -> TokenPair? {
        guard !isBusy, !isExpired, let registration, code.count == Self.codeLength else { return nil }
        complaints[.code] = nil
        isBusy = true
        defer { isBusy = false }
        do {
            let pair = try await auth.registerVerify(regToken: registration.token, code: code)
            forget()
            return pair
        } catch {
            guard let error = APIError.shown(error) else { return nil }
            switch CodeFailure(error) {
            case .wrong:
                wrongCodes += 1
                code = ""
                if wrongCodes >= Self.codeAttempts { expire() } else { complain(.codeWrong, at: .code) }
            case .expired: expire()
            case .taken(let failure):
                forget()
                place(failure, otherwise: .username)
            case .limited: complain(.limited, at: .code)
            case .offline: complain(.offline, at: .code)
            case .other: complain(.unreachable, at: .code)
            }
            return nil
        }
    }

    private func expire() {
        hasExpired = true
        vault.save(nil)
    }

    enum Resent: Equatable { case sent, failed(SignInProblem) }

    /// The same code again, to the same address. It does not get more time. Nil when nothing
    /// was asked, or when the page itself says what happened.
    func resend() async -> Resent? {
        guard !isBusy, !isResending, !isExpired, let registration, resendAt <= now() else { return nil }
        isResending = true
        defer { isResending = false }
        do {
            try await auth.registerResend(regToken: registration.token)
            resendAt = now().addingTimeInterval(Self.resendPause)
            return .sent
        } catch {
            guard let error = APIError.shown(error) else { return nil }
            if CodeFailure(error) == .expired {
                if self.registration == registration { expire() }
                return nil
            }
            if error.code == .rateLimited { resendAt = now().addingTimeInterval(error.retryAfter ?? Self.resendPause) }
            return .failed(SignInProblem(mail: error))
        }
    }

    /// After the code stopped working: once more with the same answers. After a restart of the app
    /// they are gone, because a password is never stored, and the questions start again.
    func startAgain() async {
        let address = registration?.email
        if newPassword.isEmpty || username.isEmpty {
            if let address { identifier = address }
            forget()
            go(to: .username)
        } else {
            await register()
        }
    }

    func useAnotherEmail() {
        if let address = registration?.email, identifier.isEmpty { identifier = address }
        forget()
        go(to: .identifier)
    }

    private func forget() {
        registration = nil
        hasExpired = false
        vault.save(nil)
    }

    // MARK: A registration from before

    /// Looks for a code that is still on its way.
    func findWaiting() {
        guard registration == nil, path.isEmpty, let saved = vault.load() else { return }
        if saved.expiresAt > now() { registration = saved } else { vault.save(nil) }
    }

    func resume() {
        guard let waiting = registration else { return }
        if waiting.expiresAt <= now() { return discard() }
        identifier = waiting.email
        expect(waiting)
        path = [.code]
    }

    func discard() { forget() }

    // MARK: A forgotten password

    func forgotPassword() {
        recovery.start(with: email)
        path.append(.recover)
    }

    /// Back to the password, which is a new one now.
    func recovered() {
        identifier = recovery.sentTo ?? email
        password = ""
        complaints[.password] = nil
        isUnsure = false
        hasRecovered = true
        path = [.identifier, .password]
    }
}
