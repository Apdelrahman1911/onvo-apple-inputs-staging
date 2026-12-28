import Foundation
import Observation

/// An account that Google, Apple or X just created. The server chose its name, and this is the
/// one moment to choose another. The login is installed in the app afterwards, so whatever the
/// person wanted to do runs after this question and not underneath it.
@MainActor @Observable
final class Newcomer {
    /// The server does not say that an account is new. A few minutes of age do.
    static let newness: TimeInterval = 5 * 60

    /// What the server chose.
    let given: String
    var username: String
    private(set) var isBusy = false
    private var complaint: Complaint?

    @ObservationIgnored private let pair: TokenPair
    @ObservationIgnored private let received: Date
    @ObservationIgnored private let login: BorrowedLogin
    @ObservationIgnored private let settings: SettingsAPI

    private init(pair: TokenPair, given: String, received: Date, login: BorrowedLogin, settings: SettingsAPI) {
        self.pair = pair
        self.given = given
        username = given
        self.received = received
        self.login = login
        self.settings = settings
    }

    /// Nil for an account that was here before, and when it can not be found out.
    static func meet(_ pair: TokenPair, client: APIClient = APIClient(), now: Date = Date()) async -> Newcomer? {
        let login = BorrowedLogin(access: pair.accessToken)
        await client.setTokenProvider(login)
        let settings = SettingsAPI(client: client)
        guard let user = try? await settings.get().user, let given = user.username,
              let created = user.createdAt.flatMap(RelativeTime.date(from:)),
              now.timeIntervalSince(created) < newness else { return nil }
        return Newcomer(pair: pair, given: given, received: now, login: login, settings: settings)
    }

    var problem: SignInProblem? { complaint?.text == username ? complaint?.problem : nil }

    /// True when the account has the wanted name.
    func save() async -> Bool {
        guard !isBusy else { return false }
        let wanted = AuthRules.identifier(username)
        username = wanted
        if wanted == given { return true }
        guard UsernameRules.isValid(wanted) else { return complain(.usernameInvalid) }
        isBusy = true
        defer { isBusy = false }
        do {
            try await settings.setUsername(wanted)
            return true
        } catch {
            guard let error = APIError.shown(error) else { return false }
            switch error.code {
            case .conflict: return complain(.usernameTaken)
            case .validationFailed, .invalidRequest: return complain(.usernameInvalid)
            default: return complain(SignInProblem(error))
            }
        }
    }

    private func complain(_ problem: SignInProblem) -> Bool {
        complaint = Complaint(problem: problem, text: username)
        return false
    }

    /// The login as it is now. Its access token got older while the person was thinking.
    func session(now: Date = Date()) -> TokenPair {
        TokenPair(accessToken: pair.accessToken, refreshToken: pair.refreshToken, tokenType: pair.tokenType,
                  expiresIn: max(0, pair.expiresIn - Int(now.timeIntervalSince(received))), vuse: pair.vuse)
    }
}

/// Signs a few requests with a token that the app has not taken over yet. It never refreshes:
/// a refresh token works once, and that one time belongs to the app.
private actor BorrowedLogin: TokenProviding {
    private let epoch = UUID()
    private let access: String

    init(access: String) { self.access = access }

    func credentials() -> RequestCredentials { RequestCredentials(epoch: epoch, access: access, guest: nil, scope: nil) }
    func refreshAccessToken(for original: RequestCredentials) -> String? { nil }
    func handleAuthFailure(for original: RequestCredentials) {}
}
