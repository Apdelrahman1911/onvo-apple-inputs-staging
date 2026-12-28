import Foundation

/// The one grant behind every call of a player: lobby, room list, saves and joining.
/// It is limited to this game and is all the play service ever sees of the account.
actor PlayGrants {
    private let api: PlayAPI
    private let version: Int?
    private let sessionID: String?
    private let identity: any PlayIdentity
    private let time: any PlayTime

    private var exchange: Task<String, any Error>?
    private var blockedUntil: Duration?

    init(api: PlayAPI, version: Int?, sessionID: String?, identity: any PlayIdentity, time: any PlayTime) {
        self.api = api
        self.version = version
        self.sessionID = sessionID
        self.identity = identity
        self.time = time
    }

    /// Runs an operation with the grant. The service checks a grant before it does anything,
    /// so an operation refused for a stale grant is safe to repeat once with a new one.
    func use<Value: Sendable>(_ operation: @Sendable (String) async throws -> Value) async throws -> Value {
        var mayRetry = true
        while true {
            try await checkSession()
            try checkBlock()
            let current = exchange ?? startExchange()
            let grant = try await Self.value(of: current)
            try await checkSession()
            do {
                return try await operation(grant)
            } catch {
                guard let refusal = blocking(error) as? PlayError, ["invalid_grant", "unauthorized"].contains(refusal.code)
                else { throw error }
                forget(current)
                guard mayRetry, refusal.status ?? 401 == 401 else { throw error }
                mayRetry = false
            }
        }
    }

    /// The player belongs to the sign-in it was opened with, also when that is none.
    func checkSession() async throws {
        guard await identity.sessionID() == sessionID else { throw PlayError.sessionChanged }
    }

    // MARK: Limits

    /// Every panel shares the limit, so none of them asks again before the time is over.
    private func checkBlock() throws {
        guard let blockedUntil, blockedUntil > time.now() else { return }
        throw PlayError("rate_limited", status: 429, retryAfter: blockedUntil - time.now())
    }

    private func blocking(_ error: any Error) -> any Error {
        if let error = error as? PlayError, error.code == "rate_limited", error.status == 429, let delay = error.retryAfter {
            blockedUntil = max(blockedUntil ?? .zero, time.now() + min(.seconds(60), max(.zero, delay)))
        }
        return error
    }

    // MARK: Exchange

    /// Another caller may have a newer grant already. That one stays.
    private func forget(_ used: Task<String, any Error>) {
        if exchange == used { exchange = nil }
    }

    private func startExchange() -> Task<String, any Error> {
        let task = Task {
            do {
                return try await sessionID == nil ? guestGrant() : memberGrant()
            } catch {
                // Noted here, because every caller may have given up by now. Nothing replaces
                // an exchange that still runs, so the failed one is the current one.
                exchange = nil
                throw blocking(error)
            }
        }
        exchange = task
        return task
    }

    /// The exchange is shared, so a caller that gives up only stops its own waiting.
    private static func value(of exchange: Task<String, any Error>) async throws -> String {
        let answer = OneShot<Result<String, any Error>>()
        let relay = Task { answer.resolve(await exchange.result) }
        defer { relay.cancel() }
        return try await withTaskCancellationHandler {
            try await answer.wait().get()
        } onCancel: {
            answer.resolve(.failure(PlayError.cancelled))
        }
    }

    private func guestGrant() async throws -> String {
        try await request("guest", guest: identity.guestPass)
    }

    private func memberGrant() async throws -> String {
        var isFresh = false
        var token = await identity.accessToken()
        if token == nil {
            token = try await refreshedToken()
            isFresh = true
        }
        guard let token else { throw PlayError("account_required") }
        // The token was read before this check, so it can only belong to this sign-in.
        try await checkSession()
        do {
            return try await request("account", token: token)
        } catch let refusal as PlayError where refusal.status == 401 && !isFresh {
            guard let token = try await refreshedToken() else { throw refusal }
            try await checkSession()
            return try await request("account", token: token)
        }
    }

    private func refreshedToken() async throws -> String? {
        do {
            return try await identity.refreshAccessToken()
        } catch let error as PlayError {
            throw error
        } catch {
            return nil
        }
    }

    private func request(_ kind: String, token: String? = nil, guest: GuestPass? = nil) async throws -> String {
        let body = RawJSON.object([("version", version.map { RawJSON($0) })])
        let answer = try await api.call(api.endpoint.play(kind), body: body, grant: token, guest: guest)
        guard let grant = try JSONSlices(answer).string("token"), !grant.isEmpty else { throw PlayError.serviceUnavailable }
        return grant
    }
}
