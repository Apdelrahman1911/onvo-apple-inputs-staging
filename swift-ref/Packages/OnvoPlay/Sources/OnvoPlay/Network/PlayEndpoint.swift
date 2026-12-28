import Foundation

/// Where one game talks to the play service.
struct PlayEndpoint: Sendable {
    let game: String
    private let base: String
    /// The room socket, unless admission sends the player to another edge.
    let socket: URL

    init(api: URL, game: String) throws {
        guard RoomRules.isGameID(game) else { throw PlayError("invalid_game") }
        guard var parts = URLComponents(url: api, resolvingAgainstBaseURL: true), let host = parts.host, !host.isEmpty,
              parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil,
              parts.scheme == "https" || (parts.scheme == "http" && Self.isLoopback(host))
        else { throw PlayError("invalid_endpoint") }
        while parts.path.hasSuffix("/") { parts.path.removeLast() }
        guard let root = parts.string else { throw PlayError("invalid_endpoint") }
        parts.scheme = parts.scheme == "https" ? "wss" : "ws"
        parts.path += "/play/socket"
        guard let socket = parts.url else { throw PlayError("invalid_endpoint") }
        self.game = game
        self.socket = socket
        base = root
    }

    private init(game: String, base: String, socket: URL) {
        self.game = game
        self.base = base
        self.socket = socket
    }

    /// The same service for another game.
    func with(game: String) throws -> PlayEndpoint {
        guard RoomRules.isGameID(game) else { throw PlayError("invalid_game") }
        return PlayEndpoint(game: game, base: base, socket: socket)
    }

    private static func isLoopback(_ host: String) -> Bool {
        ["127.0.0.1", "localhost", "[::1]", "::1"].contains(host)
    }

    /// A call that needs a grant.
    func play(_ path: String) throws -> URL { try url("/play/" + game + "/" + path) }
    /// A public call.
    func shared(_ suffix: String) throws -> URL { try url("/games/" + game + "/shared" + suffix) }

    private func url(_ path: String) throws -> URL {
        guard let url = URL(string: base + path) else { throw PlayError.validationFailed }
        return url
    }

    /// Only the admission service may send a one-use ticket to a separate edge.
    /// No grant and no account token ever goes to that address.
    static func socket(_ override: String?, instead current: URL) throws -> URL {
        guard let override, !override.isEmpty else { return current }
        guard let parts = URLComponents(string: override), let url = parts.url, let host = parts.host, !host.isEmpty,
              parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil,
              parts.percentEncodedPath == "/v3/play/socket",
              parts.scheme == "wss" || (parts.scheme == "ws" && host == "127.0.0.1" && current.scheme == "ws")
        else { throw PlayError("invalid_endpoint") }
        return url
    }
}
