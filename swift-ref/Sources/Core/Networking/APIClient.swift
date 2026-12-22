import Foundation

/// Supplies tokens to the client and performs session refresh. Implemented by
/// `Authenticator` (Core/Auth). Kept as a protocol so the networking layer has
/// no hard dependency on the auth store.
protocol TokenProviding: AnyObject, Sendable {
    func accessToken() async -> String?
    func anonToken() async -> String?
    /// Rotate the refresh token and return the new access token (single-flight),
    /// or `nil`/throw if refresh isn't possible.
    func refreshAccessToken() async throws -> String?
    /// Refresh failed for good — the user must re-authenticate.
    func handleAuthFailure() async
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

    private let baseURL: URL
    private let session: URLSession
    private let decoder: JSONDecoder        // success payloads (snake → camel)
    private let plainDecoder: JSONDecoder   // error envelope (keys verbatim)
    private let encoder: JSONEncoder        // request bodies (camel → snake)

    private weak var tokens: TokenProviding?

    init(baseURL: URL = OnvoConfig.apiBaseURL) {
        self.baseURL = baseURL

        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        // Fail fast on an unreachable host so the UI surfaces an error instead of
        // spinning forever. `waitsForConnectivity` (which silently waits, and pairs
        // with a 7-day resource timeout) is wrong for interactive auth/requests.
        config.waitsForConnectivity = false
        config.timeoutIntervalForResource = 30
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
        self.session = URLSession(configuration: config)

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

    func setTokenProvider(_ provider: TokenProviding) {
        self.tokens = provider
    }

    // MARK: - Public request surface

    /// Decode the `data` payload of a success envelope as `T`.
    func request<T: Decodable>(_ endpoint: Endpoint, as type: T.Type = T.self) async throws -> T {
        do {
            let (data, _) = try await perform(endpoint)
            let value = try decodeEnvelope(T.self, from: data)
            if endpoint.cache { let key = cacheKey(endpoint); Task { await ResponseCache.shared.write(key, data) } }
            return value
        } catch let error as APIError where endpoint.cache && error.rawCode == networkErrorCode {
            if let cached = await ResponseCache.shared.read(cacheKey(endpoint)),
               let value = try? decodeEnvelope(T.self, from: cached) {
                return value
            }
            throw error
        }
    }

    /// Decode `data` plus the `meta` envelope — for bare-array list endpoints
    /// whose pagination cursor lives in `meta` rather than in the body.
    func requestWithMeta<T: Decodable>(_ endpoint: Endpoint, as type: T.Type = T.self) async throws -> (T, APIMeta?) {
        do {
            let (data, _) = try await perform(endpoint)
            let env = try decodeFullEnvelope(T.self, from: data)
            if endpoint.cache { let key = cacheKey(endpoint); Task { await ResponseCache.shared.write(key, data) } }
            return (env.data, env.meta)
        } catch let error as APIError where endpoint.cache && error.rawCode == networkErrorCode {
            if let cached = await ResponseCache.shared.read(cacheKey(endpoint)),
               let env = try? decodeFullEnvelope(T.self, from: cached) {
                return (env.data, env.meta)
            }
            throw error
        }
    }

    /// Read the cached value for a cacheable endpoint WITHOUT touching the network
    /// — for stale-while-revalidate: a screen shows this instantly, then calls
    /// `request` to revalidate underneath. Returns nil if there's no fresh-enough
    /// cache or it no longer decodes.
    func cached<T: Decodable>(_ endpoint: Endpoint, as type: T.Type = T.self) async -> T? {
        guard endpoint.cache, let data = await ResponseCache.shared.read(cacheKey(endpoint)) else { return nil }
        return try? decodeEnvelope(T.self, from: data)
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
        let (data, _) = try await perform(endpoint)
        // Tolerate any/empty data shape.
        _ = try? decodeFullEnvelope(AnyCodable.self, from: data)
        return true
    }

    // MARK: - Core

    private func perform(_ endpoint: Endpoint, isRetry: Bool = false) async throws -> (Data, HTTPURLResponse) {
        let request = try await buildRequest(endpoint)
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw APIError.transport(error)
        }
        guard let http = response as? HTTPURLResponse else {
            throw APIError(httpStatus: 0, rawCode: "internal_error", message: "Malformed response.")
        }

        if (200..<300).contains(http.statusCode) {
            return (data, http)
        }

        let apiError = decodeError(from: data, status: http.statusCode)

        // Transparent refresh-and-retry, once, on a recoverable 401.
        if http.statusCode == 401, !isRetry, apiError.shouldAttemptRefresh,
           endpoint.auth != .none, let tokens {
            do {
                if let _ = try await tokens.refreshAccessToken() {
                    return try await perform(endpoint, isRetry: true)
                }
                // Refresh returned nil — no refresh token to use; genuinely signed out.
                await tokens.handleAuthFailure()
            } catch let refreshError {
                // Hard-logout ONLY when the server definitively REJECTED the refresh
                // token (invalid/expired). A transport/timeout/5xx failure is
                // transient — keep the session so we never sign the user out merely
                // because the server was unreachable.
                if Self.isAuthRejection(refreshError) { await tokens.handleAuthFailure() }
            }
        }

        throw apiError
    }

    /// True only for a server response that *definitively rejects the credentials*
    /// (a real 401/403). Transport/timeout/5xx errors return false, so a refresh
    /// that fails because the server is unreachable never triggers a logout.
    private static func isAuthRejection(_ error: Error) -> Bool {
        guard let e = error as? APIError else { return false }
        return e.httpStatus == 401 || e.httpStatus == 403 || e.code == .unauthorized || e.code == .tokenExpired
    }

    private func buildRequest(_ endpoint: Endpoint) async throws -> URLRequest {
        var components = URLComponents(
            url: baseURL.appendingPathComponent(endpoint.path),
            resolvingAgainstBaseURL: false
        )
        let items = endpoint.query.compactMap { key, value -> URLQueryItem? in
            guard let value else { return nil }
            return URLQueryItem(name: key, value: value)
        }
        if !items.isEmpty { components?.queryItems = items }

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
            if let token = await tokens?.accessToken() {
                request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            }
        case .anonOrUser:
            var token = await tokens?.accessToken()
            if token == nil { token = await tokens?.anonToken() }
            if let token {
                request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            }
        }
        return request
    }

    // MARK: - Decoding

    private func decodeEnvelope<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        try decodeFullEnvelope(type, from: data).data
    }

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
                            message: env.error.message,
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
