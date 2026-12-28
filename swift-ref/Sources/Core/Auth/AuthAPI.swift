import Foundation

/// Signing in and up, the session, and approving other apps.
struct AuthAPI: Sendable {
    let client: APIClient

    // MARK: Sign-in / sign-up

    func login(identifier: String, password: String) async throws -> TokenPair {
        try await client.request(.post("auth/login",
            body: LoginBody(identifier: identifier, password: password), auth: .none))
    }

    func exists(identifier: String) async throws -> Bool {
        let res: ExistsResponse = try await client.request(.post("auth/exists",
            body: IdentifierBody(identifier: identifier), auth: .none))
        return res.exists
    }

    // MARK: Sign in with Apple / OAuth code exchange

    func apple(identityToken: String, firstName: String?, lastName: String?, email: String?) async throws -> TokenPair {
        try await client.request(.post("auth/apple",
            body: AppleBody(identityToken: identityToken, firstName: firstName, lastName: lastName, email: email),
            auth: .none))
    }

    /// The page to sign in with Google or X. `returnUrl` is the `onvo://` address that brings
    /// the person back with `?ott=`. The server knows the allowed ones.
    func oauthURL(_ provider: String, returnUrl: String) async throws -> URL {
        struct R: Decodable { let url: String }
        let r: R = try await client.request(
            .get("auth/\(provider)/url", query: ["return_url": returnUrl], auth: .anonOrUser))
        guard let u = URL(string: r.url) else {
            throw APIError(httpStatus: 0, rawCode: "invalid_request", message: "Bad OAuth URL")
        }
        return u
    }

    /// Trades that one-time token for a session. It works once and for a minute.
    func exchangeOtt(_ ott: String) async throws -> TokenPair {
        try await client.request(.post("auth/ott/exchange", body: OttBody(ott: ott), auth: .none))
    }

    // MARK: Session lifecycle

    /// Anonymous "ONVO Guest" session (no refresh token). Re-mint on expiry.
    func anonToken() async throws -> AnonToken {
        try await client.requestAsGuest(.post("auth/token", auth: .none))
    }

    func refresh(refreshToken: String) async throws -> TokenPair {
        try await client.request(.post("auth/refresh",
            body: RefreshBody(refresh_token: refreshToken), auth: .none))
    }

    private static let statusRequest = Endpoint.get("auth/status", cache: true)

    func status() async throws -> Status { try await client.request(Self.statusRequest) }

    /// Only what the server says now. The saved answer would bring back old numbers.
    func freshStatus() async throws -> Status { try await client.fresh(Self.statusRequest) }

    /// The saved answer, so that the app can open at once. Its announcements were shown already.
    func lastStatus() async -> Status? {
        var status = await client.cached(Self.statusRequest, as: Status.self)
        status?.webModal = nil
        status?.dialog = nil
        return status
    }

    struct GuestPage: Decodable, Sendable { let webModal: Status.WebModal? }

    /// The page for somebody without an account. Members get theirs with `status()`.
    /// - Parameter done: what this device has shown often enough.
    func guestPage(done: [String]) async throws -> GuestPage {
        try await client.request(.get("webviews/next", query: done.isEmpty ? [:] : ["done": done.joined(separator: ",")], auth: .none))
    }

    /// Tells the server that its web page or dialog was shown, so it stops sending it.
    func markWebviewSeen(_ id: String) async throws {
        try await client.send(.post("webviews/\(id)/seen"))
    }

    func markDialogSeen(_ id: String) async throws {
        try await client.send(.post("dialogs/\(id)/seen"))
    }

    @discardableResult
    func logout(allDevices: Bool = false) async throws -> Bool {
        try await client.send(.post("auth/logout", body: LogoutBody(all_devices: allDevices)))
    }

    // MARK: Password / email / reset

    func changePassword(current: String, new: String) async throws {
        try await client.send(.post("auth/password/change",
            body: ChangePasswordBody(current_password: current, new_password: new)))
    }

    /// Sends a code and a link. The answer is the same for accounts that do not exist.
    func requestReset(identifier: String) async throws {
        try await client.send(.post("auth/reset/request", body: IdentifierBody(identifier: identifier), auth: .none))
    }

    func submitReset(_ proof: ResetProof, newPassword: String) async throws {
        try await client.send(.post("auth/reset/submit", body: ResetBody(proof, newPassword: newPassword), auth: .none))
    }

    /// Confirms the mail address with the token of the link.
    func verifyEmail(token: String) async throws {
        try await client.send(.post("auth/verify/submit", body: ["token": token], auth: .none))
    }

    func resendVerificationEmail() async throws {
        try await client.send(.post("auth/verify/request"))
    }

    // MARK: Signing up with a code. The account starts to exist with the right code.

    func registerStart(username: String, email: String, password: String, displayName: String?) async throws -> RegistrationStart {
        try await client.request(.post("auth/register/start",
            body: RegisterBody(username: username, email: email, password: password, display_name: displayName),
            auth: .none))
    }

    func registerVerify(regToken: String, code: String) async throws -> TokenPair {
        try await client.request(.post("auth/register/verify",
            body: RegisterVerifyBody(reg_token: regToken, code: code), auth: .none))
    }

    func registerResend(regToken: String) async throws {
        try await client.send(.post("auth/register/resend", body: RegTokenBody(reg_token: regToken), auth: .none))
    }

    // MARK: Approving another app of ONVO

    /// Lets a desktop or TV app sign in as this account. The code works once, for two minutes.
    /// The server refuses addresses that do not belong to the app.
    func authorizeApp(clientID: String, redirectURI: String) async throws -> String {
        struct Answer: Decodable { let code: String }
        return try await client.request(.post("auth/authorize", body: [
            "client_id": clientID, "redirect_uri": redirectURI,
        ]), as: Answer.self).code
    }

    // MARK: Request bodies

    private struct LoginBody: Encodable { let identifier: String; let password: String }
    private struct RegisterBody: Encodable { let username: String; let email: String; let password: String; let display_name: String? }
    private struct IdentifierBody: Encodable { let identifier: String }
    private struct OttBody: Encodable { let ott: String }
    private struct RefreshBody: Encodable { let refresh_token: String }
    private struct LogoutBody: Encodable { let all_devices: Bool }
    private struct ChangePasswordBody: Encodable { let current_password: String; let new_password: String }
    private struct ResetBody: Encodable {
        var token: String?
        var identifier: String?
        var code: String?
        let new_password: String

        init(_ proof: ResetProof, newPassword: String) {
            new_password = newPassword
            switch proof {
            case .token(let token): self.token = token
            case .code(let code, let identifier): (self.code, self.identifier) = (code, identifier)
            }
        }
    }
    private struct RegisterVerifyBody: Encodable { let reg_token: String; let code: String }
    private struct RegTokenBody: Encodable { let reg_token: String }
    /// Apple keeps the name object camelCase (`firstName`/`lastName`) — sent verbatim.
    private struct AppleBody: Encodable {
        let identity_token: String
        let user: User?
        struct User: Encodable {
            struct Name: Encodable { let firstName: String; let lastName: String }
            let name: Name?
            let email: String?
        }
        init(identityToken: String, firstName: String?, lastName: String?, email: String?) {
            self.identity_token = identityToken
            if firstName != nil || lastName != nil || email != nil {
                let name = (firstName != nil || lastName != nil)
                    ? User.Name(firstName: firstName ?? "", lastName: lastName ?? "") : nil
                self.user = User(name: name, email: email)
            } else {
                self.user = nil
            }
        }
    }
}
