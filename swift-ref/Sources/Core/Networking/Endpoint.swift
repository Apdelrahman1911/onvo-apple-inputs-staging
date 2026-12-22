import Foundation

/// A single API call, mirroring the web `lib/api` catalog: a relative path
/// (joined onto the `/v3` base), verb, query, JSON body, and what kind of auth
/// it needs. Domain API namespaces (AuthAPI, PostsAPI, …) build these.
struct Endpoint {
    /// What identity a route requires.
    enum Auth {
        /// Public route — never attach a token, never refresh (login, register, refresh, token).
        case none
        /// Real-user route — attach the user access token, refresh on expiry.
        case user
        /// Anon-allowed route — use the user token if signed in, otherwise the
        /// guest (`vuse`) token (send a message, view a story).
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
        for (k, v) in pairs where v != nil {
            self[k] = v!.description
        }
    }
}
