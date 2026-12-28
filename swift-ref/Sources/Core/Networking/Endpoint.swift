import Foundation

/// A single API call, mirroring the web `lib/api` catalog: a relative path
/// (joined onto the `/v3` base), verb, query, JSON body, and what kind of auth
/// it needs. Domain API namespaces (AuthAPI, PostsAPI, …) build these.
struct Endpoint: Sendable {
    /// What identity a route requires.
    enum Auth: Sendable {
        /// Public route — never attach a token, never refresh (login, register, refresh, token).
        case none
        /// Real-user route — attach the user access token, refresh on expiry. Signed out it
        /// sends no token, so it is also right for everything that guests can read: the server
        /// answers some of those routes with an error when a guest token comes along.
        case user
        /// Anon-allowed route — use the user token if signed in, otherwise the
        /// guest (`vuse`) token. Only where the server wants to know the guest, such as sending
        /// an anonymous question.
        case anonOrUser
    }

    var method: HTTPMethod
    var path: String
    var query: [String: String?]
    var body: AnyEncodable?
    var auth: Auth
    /// Opt-in offline cache: when true, a successful response is stored and, on a
    /// *connectivity* failure, the last-good response is served instead of throwing.
    /// GETs only — never set on mutating routes.
    var cache: Bool
    /// The server works for longer than a normal request may take.
    private(set) var isSlow = false

    init(_ method: HTTPMethod,
         _ path: String,
         query: [String: String?] = [:],
         body: AnyEncodable? = nil,
         auth: Auth = .user,
         cache: Bool = false) {
        self.method = method
        self.path = path.hasPrefix("/") ? String(path.dropFirst()) : path
        self.query = query
        self.body = body
        self.auth = auth
        self.cache = cache
    }

    func slow() -> Endpoint {
        var endpoint = self
        endpoint.isSlow = true
        return endpoint
    }

    // Ergonomic builders.
    static func get(_ path: String, query: [String: String?] = [:], auth: Auth = .user, cache: Bool = false) -> Endpoint {
        Endpoint(.get, path, query: query, auth: auth, cache: cache)
    }
    static func post(_ path: String, body: (any Encodable)? = nil, query: [String: String?] = [:], auth: Auth = .user) -> Endpoint {
        Endpoint(.post, path, query: query, body: body.map(AnyEncodable.init), auth: auth)
    }
    static func put(_ path: String, body: (any Encodable)? = nil, auth: Auth = .user) -> Endpoint {
        Endpoint(.put, path, body: body.map(AnyEncodable.init), auth: auth)
    }
    static func patch(_ path: String, body: (any Encodable)? = nil, auth: Auth = .user) -> Endpoint {
        Endpoint(.patch, path, body: body.map(AnyEncodable.init), auth: auth)
    }
    static func delete(_ path: String, body: (any Encodable)? = nil, query: [String: String?] = [:], auth: Auth = .user) -> Endpoint {
        Endpoint(.delete, path, query: query, body: body.map(AnyEncodable.init), auth: auth)
    }
}

/// Helper to drop nil query values and stringify scalars, matching the web
/// client (which omits undefined/null and serializes the rest via String()).
extension Dictionary where Key == String, Value == String? {
    init(dropping pairs: [(String, CustomStringConvertible?)]) {
        self = [:]
        for case let (key, value?) in pairs { self[key] = value.description }
    }
}
