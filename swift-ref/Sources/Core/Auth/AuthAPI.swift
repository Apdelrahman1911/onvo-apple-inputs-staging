import Foundation

/// The `/auth/*` endpoints. Login/register/refresh/token are public (auth:
/// `.none`); status/logout/password require the user token. Mirrors the web
/// auth surface but, unlike web, refresh runs directly against the API (there
/// is no same-origin BFF route on device).
struct AuthAPI: Sendable {
    let client: APIClient

    // MARK: Sign-in / sign-up

    func login(identifier: String, password: String) async throws -> TokenPair {
        try await client.request(.post("auth/login",
            body: LoginBody(identifier: identifier, password: password), auth: .none))
    }

    /// Immediate registration (the native path): creates the account now and
    /// returns tokens; email verification is sent async.
    func register(username: String, email: String, password: String, displayName: String?) async throws -> TokenPair {
        try await client.request(.post("auth/register",
            body: RegisterBody(username: username, email: email, password: password, display_name: displayName),
            auth: .none))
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

    /// One-time provider authorize URL for the native ASWebAuthenticationSession
    /// flow. `provider` is "google" or "twitter". `returnUrl` is the `onvo://`
    /// deep link the API will 302 us to once the OAuth round-trip completes
    /// (with `?ott=<token>` appended). Must match the API's
    /// OAUTH_RETURN_URL_ALLOWLIST or the call 400s.
    func oauthURL(_ provider: String, returnUrl: String) async throws -> URL {
        struct R: Decodable { let url: String }
        // `return_url` MUST go through the endpoint's `query` (→ URLComponents
        // queryItems), NOT be glued into the path. APIClient builds the URL with
        // `baseURL.appendingPathComponent(path)`, which escapes a literal "?" into
        // the path — so "auth/google/url?return_url=onvo://…" became the path
        // "auth/google/url%3Freturn_url=…" with no query, and the API 404'd.
        let r: R = try await client.request(
            .get("auth/\(provider)/url", query: ["return_url": returnUrl], auth: .anonOrUser))
        guard let u = URL(string: r.url) else {
            throw APIError(httpStatus: 0, rawCode: "invalid_request", message: "Bad OAuth URL")
        }
        return u
    }

    /// Trade the one-time token (extracted from the onvo:// callback URL after
    /// the API's 302) for an onvo access/refresh pair. Single-use; expires in
    /// 60 seconds. Used by both Google and Twitter — the API doesn't care
    /// which provider issued the OTT.
    func exchangeOtt(_ ott: String) async throws -> TokenPair {
        try await client.request(.post("auth/ott/exchange", body: OttBody(ott: ott), auth: .none))
    }

    // MARK: Session lifecycle

    /// Anonymous "ONVO Guest" session (no refresh token). Re-mint on expiry.
    func anonToken() async throws -> AnonToken {
        try await client.request(.post("auth/token", auth: .none))
    }

    func refresh(refreshToken: String) async throws -> TokenPair {
        try await client.request(.post("auth/refresh",
            body: RefreshBody(refresh_token: refreshToken), auth: .none))
    }

    func status() async throws -> Status {
        try await client.request(.get("auth/status", cache: true))
    }

    /// Report that the server-driven webview modal with this id was shown. The
    /// server counts the impression and stops serving it once its cap is reached.
    func markWebviewSeen(_ id: String) async throws {
        _ = try await client.send(.post("webviews/\(id)/seen"))
    }

    /// Report that the server-driven native dialog with this id was shown. Same
    /// cap mechanism as `markWebviewSeen`.
    func markDialogSeen(_ id: String) async throws {
        _ = try await client.send(.post("dialogs/\(id)/seen"))
    }

    @discardableResult
    func logout(allDevices: Bool = false) async throws -> Bool {
        try await client.send(.post("auth/logout", body: LogoutBody(all_devices: allDevices)))
    }

    // MARK: Password / email / reset

    func changePassword(current: String, new: String) async throws {
        _ = try await client.send(.post("auth/password/change",
            body: ChangePasswordBody(current_password: current, new_password: new)))
    }

    func requestReset(identifier: String) async throws {
        _ = try await client.send(.post("auth/reset/request", body: IdentifierBody(identifier: identifier), auth: .none))
    }

    func submitReset(identifier: String, code: String, newPassword: String) async throws {
        _ = try await client.send(.post("auth/reset/submit",
            body: ResetSubmitBody(identifier: identifier, code: code, new_password: newPassword), auth: .none))
    }

    func resendVerificationEmail() async throws {
        _ = try await client.send(.post("auth/verify/request"))
    }

    // MARK: Deferred registration (code path)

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
        _ = try await client.send(.post("auth/register/resend", body: RegTokenBody(reg_token: regToken), auth: .none))
    }

    // MARK: Request bodies (wire-exact field names; encoded verbatim)

    private struct LoginBody: Encodable { let identifier: String; let password: String }
    private struct RegisterBody: Encodable { let username: String; let email: String; let password: String; let display_name: String? }
    private struct IdentifierBody: Encodable { let identifier: String }
    private struct OttBody: Encodable { let ott: String }
    private struct RefreshBody: Encodable { let refresh_token: String }
    private struct LogoutBody: Encodable { let all_devices: Bool }
    private struct ChangePasswordBody: Encodable { let current_password: String; let new_password: String }
    private struct ResetSubmitBody: Encodable { let identifier: String; let code: String; let new_password: String }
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
