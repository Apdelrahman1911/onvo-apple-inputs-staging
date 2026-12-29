import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import OnvoPlay

/// Capture identity and the selected bearer in a single actor call. A
/// refresh rotates the bearer. An account switch also rotates the epoch.
struct RequestCredentials: Sendable {
    let epoch: UUID
    let access: String?
    let guest: String?
    let scope: String?
}

protocol TokenProviding: AnyObject, Sendable {
    func credentials() async -> RequestCredentials
    /// Like `credentials()`, but renews an access token that is about to expire.
    func freshCredentials() async -> RequestCredentials
    func refreshAccessToken(for original: RequestCredentials) async throws -> String?
    func handleAuthFailure(for original: RequestCredentials) async
    /// The server refuses the whole app here, see `APIErrorCode.regionBlocked`.
    func regionRefused() async
}

extension TokenProviding {
    func freshCredentials() async -> RequestCredentials { await credentials() }
    func regionRefused() async {}
}

/// An answer, and whether it is the one of last time.
struct Reading<Value> {
    let value: Value
    let meta: APIMeta?
    /// Why this comes from the offline cache. Nil when the server sent it now.
    let failure: APIError?
}

/// The HTTP core for the onvo API. Mirrors the web `client.ts` contract:
/// `{ data }` success envelopes, `{ error }` error envelopes, and a single
/// transparent token-refresh-and-retry on a recoverable 401.
actor APIClient {
    static let shared = APIClient()

    /// The app's marketing version (CFBundleShortVersionString), sent on every
    /// request as `X-Onvo-App-Version` so the server can target version-gated
    /// surfaces (e.g. an "update available" dialog). Read from the bundle, so it
    /// tracks the Xcode version bump automatically — nothing else to edit.
    static let appVersion = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0.0.0"

    nonisolated let baseURL: URL
    private let session: URLSession
    /// For large bodies, which can take minutes on a slow connection, and for requests that
    /// the server works on for up to two minutes before it says anything.
    private let patientSession: URLSession
    nonisolated let offlineCache: ResponseCache
    private let decoder: JSONDecoder        // success payloads (snake → camel)
    private let plainDecoder: JSONDecoder   // error envelope (keys verbatim)
    private let encoder: JSONEncoder        // request bodies (camel → snake)

    private let guestPass: GuestPass
    private weak var tokens: TokenProviding?
    /// Set for a client that keeps its login alive.
    private let ownTokens: TokenProviding?

    /// - Parameter tokens: signs every request from the first one on. The client keeps it.
    init(baseURL: URL = OnvoConfig.apiBaseURL, offlineCache: ResponseCache = .shared, guestPass: GuestPass = .shared,
         tokens: TokenProviding? = nil) {
        self.baseURL = baseURL
        ownTokens = tokens
        self.tokens = tokens
        self.guestPass = guestPass
        self.offlineCache = offlineCache

        // Fail fast on an unreachable host so the UI surfaces an error instead of
        // spinning forever.
        self.session = URLSession(configuration: Self.sessionConfiguration(idle: 20, whole: 30))
        self.patientSession = URLSession(configuration: Self.sessionConfiguration(idle: 120, whole: 600))

        let dec = JSONDecoder()
        dec.keyDecodingStrategy = .convertFromSnakeCase
        self.decoder = dec
        self.plainDecoder = JSONDecoder()

        // Request bodies are encoded verbatim — body structs declare wire-exact
        // field names (snake_case where the API uses it). No global conversion,
        // so payloads that need literal camelCase keys (Apple's name object)
        // pass through unchanged.
        self.encoder = JSONEncoder()
    }

    deinit {
        // Otherwise a session stays in memory for good. Requests that run still finish.
        session.finishTasksAndInvalidate()
        patientSession.finishTasksAndInvalidate()
    }

    /// `idle` limits the silence between two packets, `whole` the entire exchange.
    static func sessionConfiguration(idle: TimeInterval, whole: TimeInterval) -> URLSessionConfiguration {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpShouldSetCookies = false
        config.timeoutIntervalForRequest = idle
        config.timeoutIntervalForResource = whole
        // `waitsForConnectivity` (which silently waits, and pairs with a 7-day
        // resource timeout) is wrong for interactive auth/requests.
        #if !canImport(FoundationNetworking)
        config.waitsForConnectivity = false
        #endif
        // Session-wide headers sent on EVERY request: the app version (for
        // server-side version gating, e.g. update prompts) + platform tag.
        config.httpAdditionalHeaders = [
            "Accept": "application/json",
            "X-Onvo-App-Version": APIClient.appVersion,
            "X-Onvo-Platform": "ios",
        ]
        // Screenshot/demo mode: serve canned fixtures instead of hitting the API,
        // so the real SwiftUI renders with representative content offline.
        if DemoMode.isActive {
            config.protocolClasses = [DemoURLProtocol.self] + (config.protocolClasses ?? [])
        }
        return config
    }

    /// For `bearer(refresh:)`.
    var tokenProvider: TokenProviding? { tokens }

    func setTokenProvider(_ provider: TokenProviding) {
        self.tokens = provider
    }

    // MARK: - Public request surface

    func request<T: Decodable>(_ endpoint: Endpoint, as type: T.Type = T.self) async throws -> T {
        try await reading(endpoint, as: type).value
    }

    /// Keep a delayed play observation bound to the sign-in that opened the game.
    /// A signed-out player uses an app-local guest ID and never sends an access token.
    func playObservation<T: Decodable>(_ endpoint: Endpoint, login: String?) async throws -> T {
        let original = await freshIdentity(for: endpoint)
        if endpoint.auth != .none {
            guard let login, let original, original.access != nil, original.epoch.uuidString == login
            else { throw CancellationError() }
        }
        let (data, _) = try await perform(endpoint, original: original)
        return try decodeFullEnvelope(T.self, from: data).data
    }

    /// For answers that must be true now, such as what a read receipt goes out for. It is still
    /// saved for `cached`, but without a connection this throws.
    func fresh<T: Decodable>(_ endpoint: Endpoint, as type: T.Type = T.self) async throws -> T {
        let answer = try await reading(endpoint, as: type)
        if let failure = answer.failure { throw failure }
        return answer.value
    }

    /// The bearer, offline directory and response must belong to the same login.
    /// Keep disk writes off the request path and serialize them by admission order.
    func reading<T: Decodable>(_ endpoint: Endpoint, as type: T.Type = T.self) async throws -> Reading<T> {
        let original = await freshIdentity(for: endpoint)
        let ticket: ResponseCache.Ticket?
        if endpoint.cache, endpoint.method == .get, original?.access != nil, let scope = original?.scope {
            ticket = await offlineCache.begin(cacheKey(endpoint), scope: scope)
        } else {
            ticket = nil
        }

        var admitted: Data?
        var invalidated = false
        defer {
            if let ticket, !invalidated {
                let bytes = admitted
                Task { [offlineCache] in await offlineCache.finish(ticket, data: bytes) }
            }
        }

        do {
            let (data, _) = try await perform(endpoint, original: original)
            let env = try decodeFullEnvelope(type, from: data)
            admitted = data
            return Reading(value: env.data, meta: env.meta, failure: nil)
        } catch let error as APIError {
            if let ticket, [401, 403, 404, 451].contains(error.httpStatus) {
                invalidated = true
                await offlineCache.finish(ticket, data: nil, invalidate: true)
            }
            if error.httpStatus == 0, error.rawCode == networkErrorCode, ticket != nil,
               let value = await readCache(endpoint, as: type, original: original) {
                return Reading(value: value.data, meta: value.meta, failure: error)
            }
            throw error
        }
    }

    /// For signed-in screens that paint a last-known value before revalidating.
    func cached<T: Decodable>(_ endpoint: Endpoint, as type: T.Type = T.self) async -> T? {
        let original = await identity(for: endpoint)
        return await readCache(endpoint, as: type, original: original)?.data
    }

    private func readCache<T: Decodable>(_ endpoint: Endpoint, as type: T.Type,
                                         original: RequestCredentials?) async -> APIEnvelope<T>? {
        guard endpoint.cache, endpoint.method == .get, let original, original.access != nil,
              let scope = original.scope,
              let data = await offlineCache.read(cacheKey(endpoint), scope: scope),
              await tokens?.credentials().epoch == original.epoch, !Task.isCancelled else { return nil }
        return try? decodeFullEnvelope(type, from: data)
    }

    private func identity(for endpoint: Endpoint) async -> RequestCredentials? {
        if endpoint.auth == .none { return nil }
        return await tokens?.credentials()
    }

    /// Routes that guests can use too answer an expired token as if nobody were signed in,
    /// without a 401, so the token has to be renewed before the request.
    private func freshIdentity(for endpoint: Endpoint) async -> RequestCredentials? {
        if endpoint.auth == .none { return nil }
        return await tokens?.freshCredentials()
    }

    private func ensureCurrent(_ original: RequestCredentials?) async throws {
        try Task.checkCancellation()
        if let original, await tokens?.credentials().epoch != original.epoch { throw CancellationError() }
    }

    /// Wire value of a transport/connectivity failure (see `APIError.transport`).
    /// Cache fallback triggers ONLY on this — never on a real HTTP error.
    private let networkErrorCode = "network_error"

    /// Stable cache key: method + path + sorted query (so paginated pages key apart).
    private func cacheKey(_ e: Endpoint) -> String {
        let q = e.query.compactMapValues { $0 }
            .sorted { $0.key < $1.key }
            .map { "\($0.key)=\($0.value)" }
            .joined(separator: "&")
        return "\(e.method.rawValue):\(e.path)?\(q)"
    }

    /// Fire a request whose `data` we don't care about (returns `{ ok: true }`
    /// or similar). Still validates the success/error envelope.
    @discardableResult
    func send(_ endpoint: Endpoint) async throws -> Bool {
        let (data, _) = try await perform(endpoint, original: await freshIdentity(for: endpoint))
        // Tolerate any/empty data shape.
        _ = try? decodeFullEnvelope(AnyCodable.self, from: data)
        return true
    }

    /// Asks for a grant as the guest of this device. No other request carries a cookie.
    func requestAsGuest<T: Decodable>(_ endpoint: Endpoint, as type: T.Type = T.self) async throws -> T {
        let (data, http) = try await guestPass.present { cookie in
            var request = try await self.buildRequest(endpoint, original: nil)
            request.httpShouldHandleCookies = false
            request.setValue(cookie, forHTTPHeaderField: "Cookie")
            do {
                let (data, response) = try await self.session.data(for: request, delegate: RedirectRefusal())
                guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
                return ((data, http), http.value(forHTTPHeaderField: "Set-Cookie"))
            } catch {
                try Task.checkCancellation()
                throw APIError.transport(error)
            }
        }
        guard (200..<300).contains(http.statusCode) else { throw decodeError(from: data, status: http.statusCode) }
        return try decodeFullEnvelope(type, from: data).data
    }

    // MARK: - Core

    private func perform(_ endpoint: Endpoint, original: RequestCredentials?,
                         isRetry: Bool = false) async throws -> (Data, HTTPURLResponse) {
        try await ensureCurrent(original)
        let request = try buildRequest(endpoint, original: original)
        let (data, response): (Data, URLResponse)
        do {
            let isPatient = endpoint.isSlow || (request.httpBody?.count ?? 0) > 256 * 1024
            // The API never redirects. A network that does would get the token and the body.
            (data, response) = try await (isPatient ? patientSession : session).data(for: request, delegate: RedirectRefusal())
        } catch {
            try await ensureCurrent(original)
            throw APIError.transport(error)
        }
        try await ensureCurrent(original)
        guard let http = response as? HTTPURLResponse else {
            throw APIError(httpStatus: 0, rawCode: "internal_error", message: "Malformed response.")
        }

        if (200..<300).contains(http.statusCode) { return (data, http) }

        let apiError = decodeError(from: data, status: http.statusCode)
        if http.statusCode == 451 { await tokens?.regionRefused() }
        guard http.statusCode == 401, !isRetry else { throw apiError }
        return try await perform(endpoint, original: try await renew(original, after: apiError), isRetry: true)
    }

    /// New credentials of the same login after a 401, or the reason why there are none.
    private func renew(_ original: RequestCredentials?, after apiError: APIError) async throws -> RequestCredentials {
        guard apiError.shouldAttemptRefresh, let original, original.access != nil, let tokens else { throw apiError }

        // A resource may still refuse access after a successful refresh. Only
        // rejection of the refresh itself should invalidate the login.
        let rotated: String?
        do {
            rotated = try await tokens.refreshAccessToken(for: original)
        } catch {
            if Self.isAuthRejection(error) { await tokens.handleAuthFailure(for: original) }
            throw error
        }
        guard rotated != nil else {
            await tokens.handleAuthFailure(for: original)
            throw apiError
        }
        let retry = await tokens.credentials()
        guard retry.epoch == original.epoch, retry.access != nil else { throw CancellationError() }
        return retry
    }

    /// Opens a route that keeps sending. Signs the request like any other and refreshes an
    /// expired token once. Every other status is left to the caller.
    func open(_ endpoint: Endpoint, over transport: any EventStreamTransport) async throws -> EventStreamAnswer {
        let original = await freshIdentity(for: endpoint)
        let first = try await openOnce(endpoint, original: original, over: transport)
        guard first.http.statusCode == 401 else { return first }
        let retry = try await renew(original, after: decodeError(from: try await first.body(), status: 401))
        let second = try await openOnce(endpoint, original: retry, over: transport)
        guard second.http.statusCode == 401 else { return second }
        throw decodeError(from: try await second.body(), status: 401)
    }

    private func openOnce(_ endpoint: Endpoint, original: RequestCredentials?,
                          over transport: any EventStreamTransport) async throws -> EventStreamAnswer {
        try await ensureCurrent(original)
        var request = try buildRequest(endpoint, original: original)
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        let answer = try await transport.open(request)
        try await ensureCurrent(original)
        return answer
    }

    /// True only for a server response that *definitively rejects the credentials*
    /// (a real 401/403). Transport/timeout/5xx errors return false, so a refresh
    /// that fails because the server is unreachable never triggers a logout.
    private static func isAuthRejection(_ error: Error) -> Bool {
        guard let e = error as? APIError else { return false }
        return e.httpStatus == 401 || e.httpStatus == 403 || e.code == .unauthorized || e.code == .tokenExpired
    }

    private func buildRequest(_ endpoint: Endpoint, original: RequestCredentials?) throws -> URLRequest {
        // Names and numbers in a path can come from a link. None may lead to another route.
        guard !endpoint.path.split(separator: "/").contains(where: { $0 == "." || $0 == ".." }) else {
            throw APIError(httpStatus: 0, rawCode: "invalid_request", message: "Bad path.")
        }
        var components = URLComponents(
            url: baseURL.appendingPathComponent(endpoint.path),
            resolvingAgainstBaseURL: false
        )
        let items = endpoint.query.compactMap { key, value -> URLQueryItem? in
            guard let value else { return nil }
            return URLQueryItem(name: key, value: value)
        }
        if !items.isEmpty {
            components?.queryItems = items
            // URLComponents leaves a plus sign as it is, and the server reads it as a space.
            let query = components?.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
            components?.percentEncodedQuery = query
        }

        guard let url = components?.url else {
            throw APIError(httpStatus: 0, rawCode: "invalid_request", message: "Bad URL for \(endpoint.path).")
        }

        var request = URLRequest(url: url)
        request.httpMethod = endpoint.method.rawValue

        if let body = endpoint.body {
            request.httpBody = try encoder.encode(body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        // Attach bearer per the route's auth requirement.
        switch endpoint.auth {
        case .none:
            break
        case .user:
            if let token = original?.access {
                request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            }
        case .anonOrUser:
            if let token = original?.access ?? original?.guest {
                request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            }
        }
        return request
    }

    // MARK: - Decoding

    private func decodeFullEnvelope<T: Decodable>(_ type: T.Type, from data: Data) throws -> APIEnvelope<T> {
        do {
            return try decoder.decode(APIEnvelope<T>.self, from: data)
        } catch {
            throw APIError.decoding(error)
        }
    }

    private func decodeError(from data: Data, status: Int) -> APIError {
        if let env = try? plainDecoder.decode(APIErrorEnvelope.self, from: data) {
            return APIError(httpStatus: status, rawCode: env.error.code,
                            message: env.error.message ?? HTTPURLResponse.localizedString(forStatusCode: status),
                            details: env.error.details?.mapValues(\.value))
        }
        return APIError(httpStatus: status, rawCode: fallbackCode(for: status),
                        message: HTTPURLResponse.localizedString(forStatusCode: status))
    }

    private func fallbackCode(for status: Int) -> String {
        switch status {
        case 400: return "invalid_request"
        case 401: return "unauthorized"
        case 403: return "forbidden"
        case 404: return "not_found"
        case 409: return "conflict"
        case 422: return "validation_failed"
        case 429: return "rate_limited"
        case 451: return "region_blocked"
        case 503: return "service_unavailable"
        default: return "internal_error"
        }
    }
}
