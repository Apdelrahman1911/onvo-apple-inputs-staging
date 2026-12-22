import Foundation

/// Owns the token lifecycle: persists the signed-in session, performs
/// single-flight rotating refresh, and mints/holds the anonymous "ONVO Guest"
/// token. Conforms to `TokenProviding` so `APIClient` can pull bearers and
/// trigger refresh without knowing about storage.
actor Authenticator: TokenProviding {
    private let store: TokenStore
    private let auth: AuthAPI

    private var cachedAccess: String?
    private var cachedAnon: String?
    private var refreshTask: Task<TokenPair, Error>?

    /// Invoked when refresh fails for good — the SessionStore wires this to a
    /// hard logout + route back to the auth flow.
    var onAuthFailure: (@Sendable () async -> Void)?

    init(store: TokenStore = TokenStore(), client: APIClient) {
        self.store = store
        self.auth = AuthAPI(client: client)
        self.cachedAccess = store.string(.access)
        self.cachedAnon = store.string(.anon)
    }

    func setAuthFailureHandler(_ handler: @escaping @Sendable () async -> Void) {
        onAuthFailure = handler
    }

    // MARK: TokenProviding

    func accessToken() async -> String? { cachedAccess }
    func anonToken() async -> String? { cachedAnon }

    func refreshAccessToken() async throws -> String? {
        if let existing = refreshTask {
            return try await existing.value.accessToken
        }
        guard let refreshToken = store.string(.refresh) else { return nil }

        let task = Task<TokenPair, Error> { [auth] in
            try await auth.refresh(refreshToken: refreshToken)
        }
        refreshTask = task
        do {
            let pair = try await task.value
            refreshTask = nil
            applyUserSession(pair)
            return pair.accessToken
        } catch {
            refreshTask = nil
            throw error
        }
    }

    func handleAuthFailure() async {
        clearUserSession()
        await onAuthFailure?()
    }

    // MARK: Session mutation

    var hasStoredSession: Bool { store.string(.refresh) != nil }

    func applyUserSession(_ pair: TokenPair) {
        cachedAccess = pair.accessToken
        store.set(pair.accessToken, for: .access)
        store.set(pair.refreshToken, for: .refresh)
        store.set(pair.vuse, for: .vuse)
        let expiry = Date().addingTimeInterval(TimeInterval(pair.expiresIn))
        store.set(String(Int(expiry.timeIntervalSince1970)), for: .accessExpiry)
    }

    func clearUserSession() {
        cachedAccess = nil
        store.clearUser()
    }

    // MARK: Guest / anonymous token

    /// Ensure a guest session exists so a logged-out visitor can send anonymous
    /// questions / view stories. The anon token has no refresh path — re-mint on
    /// expiry (the caller retries after a 401 on an anon route).
    @discardableResult
    func ensureAnonToken() async throws -> String {
        if let cachedAnon { return cachedAnon }
        let res = try await auth.anonToken()
        cachedAnon = res.token
        store.set(res.token, for: .anon)
        store.set(res.vuse, for: .anonVuse)
        return res.token
    }

    func refreshAnonToken() async throws -> String {
        cachedAnon = nil
        store.remove(.anon)
        return try await ensureAnonToken()
    }
}
