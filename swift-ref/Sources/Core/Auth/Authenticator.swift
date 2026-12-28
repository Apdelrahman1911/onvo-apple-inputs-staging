import Foundation

/// Why a login ended without a sign-out on this device.
enum LoginEnding: Equatable, Sendable {
    /// Signed out from another device, a new password, or not used for a long time.
    case expired
    /// The account may not use ONVO.
    case blocked
}

/// Owns the token lifecycle: persists the signed-in session, performs
/// single-flight rotating refresh, and mints/holds the anonymous "ONVO Guest"
/// token. Conforms to `TokenProviding` so `APIClient` can pull bearers and
/// trigger refresh without knowing about storage.
actor Authenticator: TokenProviding {
    private let store: TokenStore
    private let auth: AuthAPI

    private var cachedAccess: String?
    private var cachedAnon: String?
    private var epoch = UUID()
    private var activeScope: String?
    private var refreshTask: Task<String?, Error>?
    /// Why the last refresh was refused.
    private var refusal: LoginEnding = .expired
    private let leftWork: LeftWork
    private var minting: Task<Void, Never>?
    private var mintedAt: Date?

    /// Runs when the server ended the login. The app goes on as a guest then.
    private var onAuthFailure: (@Sendable (LoginEnding) async -> Void)?
    /// Runs when the server refuses this whole app for the place somebody is in.
    private var onRegionRefusal: (@Sendable () async -> Void)?

    init(store: TokenStore = TokenStore(), client: APIClient, leftWork: LeftWork = LeftWork()) {
        self.store = store
        self.leftWork = leftWork
        self.auth = AuthAPI(client: client)
        self.cachedAccess = store.string(.access)
        self.cachedAnon = store.string(.anon)
        self.activeScope = store.string(.vuse)
    }

    func setHandlers(ended: @escaping @Sendable (LoginEnding) async -> Void, region: @escaping @Sendable () async -> Void) {
        onAuthFailure = ended
        onRegionRefusal = region
    }

    // MARK: TokenProviding

    func credentials() -> RequestCredentials {
        RequestCredentials(epoch: epoch, access: cachedAccess, guest: cachedAnon, scope: activeScope)
    }

    /// The credentials for a new request. Pages that guests can read too answer an expired
    /// token as if nobody were signed in instead of refusing it, so the token is renewed before.
    func freshCredentials() async -> RequestCredentials {
        let current = credentials()
        if current.access == nil { await renewGuest() }
        guard current.access != nil, let expiry = store.string(.accessExpiry).flatMap(Double.init),
              Date().timeIntervalSince1970 > expiry - 30 else { return current }
        _ = try? await refreshAccessToken(for: current)
        return credentials()
    }

    func refreshAccessToken(for original: RequestCredentials) async throws -> String? {
        guard original.epoch == epoch else { throw CancellationError() }
        // A late 401 for a previous token should reuse the successor.
        if cachedAccess != original.access { return cachedAccess }
        if let existing = refreshTask { return try await existing.value }
        guard let refreshToken = store.string(.refresh) else { return nil }

        // All waiters observe the same result only after the new pair is
        // installed. An old request can never sign a logged-out user back in.
        let task = Task<String?, Error> {
            defer { if original.epoch == self.epoch { self.refreshTask = nil } }
            let pair: TokenPair
            do {
                pair = try await self.auth.refresh(refreshToken: refreshToken)
            } catch {
                self.refusal = (error as? APIError)?.isSuspended == true ? .blocked : .expired
                throw error
            }
            try Task.checkCancellation()
            guard original.epoch == self.epoch else { throw CancellationError() }
            self.install(pair)
            return pair.accessToken
        }
        refreshTask = task
        return try await task.value
    }

    func handleAuthFailure(for original: RequestCredentials) async {
        guard epoch == original.epoch, cachedAccess == original.access else { return }
        // Said first: an app that is closed right now still knows whose drafts wait here.
        leftWork.owner = account ?? leftWork.owner
        let ending = refusal
        await clearUserSession()
        if cachedAccess == nil { await onAuthFailure?(ending) }
    }

    func regionRefused() async { await onRegionRefusal?() }

    /// The account of the login, also while nothing can be loaded.
    var account: String? { cachedAccess.flatMap(AccessTokenClaims.init)?.sub }

    /// Tells the server that the login is over. The app ends its own part in any case.
    /// - Returns: false when nobody knows whether the server heard it.
    func tellSignOut(everywhere: Bool, within limit: Duration = .seconds(8)) async -> Bool {
        let (answers, answer) = AsyncStream<Bool>.makeStream()
        let call = Task { [auth] in
            do {
                _ = try await auth.logout(allDevices: everywhere)
                answer.yield(true)
            } catch {
                // The session had ended already, or the account may not have one any more.
                answer.yield([401, 403].contains((error as? APIError)?.httpStatus))
            }
        }
        // Somebody who wants to leave does not wait for a network that is almost gone. Cancelling
        // alone is not enough: a token that is being renewed does not stop for one request.
        let clock = Task {
            try await Task.sleep(for: limit)
            answer.yield(false)
        }
        defer {
            call.cancel()
            clock.cancel()
        }
        for await isHeard in answers { return isHeard }
        return false
    }

    // MARK: Session mutation

    /// Whether the app opens with a login.
    var hasStoredSession: Bool {
        guard store.string(.refresh) != nil else { return false }
        restore()
        return true
    }

    /// iOS can start the app before the phone was unlocked for the first time. The keychain was
    /// closed then, and what `init` found says nothing.
    private func restore() {
        if cachedAccess == nil {
            cachedAccess = store.string(.access)
            activeScope = store.string(.vuse)
        }
        if cachedAnon == nil { cachedAnon = store.string(.anon) }
    }

    @discardableResult
    func applyUserSession(_ pair: TokenPair) -> UUID {
        invalidateRequests()
        install(pair)
        return epoch
    }

    private func invalidateRequests() {
        epoch = UUID()
        refreshTask?.cancel()
        refreshTask = nil
    }

    private func install(_ pair: TokenPair) {
        refusal = .expired
        activeScope = pair.vuse
        cachedAccess = pair.accessToken
        store.set(pair.accessToken, for: .access)
        store.set(pair.refreshToken, for: .refresh)
        store.set(pair.vuse, for: .vuse)
        let expiry = Date().addingTimeInterval(TimeInterval(pair.expiresIn))
        store.set(String(Int(expiry.timeIntervalSince1970)), for: .accessExpiry)
    }

    func clearUserSession(ifCurrent original: UUID? = nil) async {
        guard original == nil || original == epoch else { return }
        invalidateRequests()
        activeScope = nil
        cachedAccess = nil
        store.clearUser()
        await auth.client.offlineCache.clearAll()
    }

    // MARK: Guests

    /// What a guest needs to ask questions and to see stories.
    func ensureAnonToken() async throws {
        guard cachedAnon == nil || isGuestTokenOld else { return }
        let answer = try await auth.anonToken()
        cachedAnon = answer.token
        store.set(answer.token, for: .anon)
        store.set(answer.vuse, for: .anonVuse)
    }

    private var isGuestTokenOld: Bool {
        guard let expiry = cachedAnon.flatMap(AccessTokenClaims.init)?.exp else { return false }
        return Date().timeIntervalSince1970 > expiry - 30
    }

    /// The token of a guest can not be refreshed, only replaced. All requests of a moment wait for
    /// one new token, and a server that gives none is not asked again for a minute.
    private func renewGuest() async {
        guard cachedAnon != nil, isGuestTokenOld else { return }
        if let minting { return await minting.value }
        if let mintedAt, Date().timeIntervalSince(mintedAt) < 60 { return }
        mintedAt = Date()
        let task = Task {
            _ = try? await self.ensureAnonToken()
            self.minting = nil
        }
        minting = task
        await task.value
    }
}
