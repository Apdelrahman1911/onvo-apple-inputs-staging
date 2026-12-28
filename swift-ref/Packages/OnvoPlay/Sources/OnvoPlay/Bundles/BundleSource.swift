import Foundation

/// The public places a published game can come from, in the order the browser player asks them.
struct BundleSource: Equatable {
    /// The description of a build whose files are on the CDN.
    let archive: URL
    /// The whole game as text. Older servers have it, and pages that were published through them.
    let bundle: URL

    static func all(for game: PlayGame, web: URL) -> [BundleSource] {
        // Without a digest nothing could tell the right bytes from wrong ones on the edge.
        let page = game.sha256.flatMap { digest in game.pageURL.flatMap { Self.edge(page: $0, digest: digest) } }
        return [page, site(game: game, web: web)].compactMap { $0 }
    }

    /// Two inert files next to the published page. Nil when the address is not a plain one.
    static func edge(page: URL, digest: String) -> BundleSource? {
        guard var parts = URLComponents(url: page, resolvingAgainstBaseURL: true), isSecure(parts),
              parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil,
              SHA256Digest.isValid(digest) else { return nil }
        if parts.percentEncodedPath.hasSuffix("/") { parts.percentEncodedPath.removeLast() }
        return BundleSource(folder: parts, digest: digest, bundleName: "game.txt")
    }

    /// ONVO's own copy. It returns exactly this build, or nothing once a newer one is live.
    static func site(game: PlayGame, web: URL) -> BundleSource? {
        guard var parts = URLComponents(url: web, resolvingAgainstBaseURL: true), isSecure(parts),
              let id = game.id.addingPercentEncoding(withAllowedCharacters: .urlUnreserved) else { return nil }
        parts.percentEncodedPath = "/game/\(id)"
        parts.fragment = nil
        return BundleSource(folder: parts, digest: game.sha256, bundleName: "game.js")
    }

    private init?(folder: URLComponents, digest: String?, bundleName: String) {
        func file(_ name: String) -> URL? {
            var parts = folder
            parts.percentEncodedPath += "/" + name
            parts.queryItems = digest.map { [URLQueryItem(name: "digest", value: $0)] }
            return parts.url
        }
        guard let archive = file("game.json"), let bundle = file(bundleName) else { return nil }
        self.archive = archive
        self.bundle = bundle
    }

    /// Where archives may lie: ONVO's CDN. A development server on this very machine may keep its own.
    static func isArchiveHost(_ url: URL, web: URL) -> Bool {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: true), let host = parts.host?.lowercased(),
              parts.user == nil, parts.password == nil else { return false }
        if isLocal(url) { return isLocal(web) && url.port == web.port }
        return parts.scheme == "https" && parts.port == nil
            && (["cdn.onvo.me", "cdn.oblien.com"].contains(host) || host.hasSuffix(".cdn.oblien.com"))
    }

    /// HTTPS, or a server on this very machine during development.
    private static func isSecure(_ parts: URLComponents) -> Bool {
        guard let host = parts.host, !host.isEmpty else { return false }
        return parts.scheme == "https" || parts.url.map(isLocal) == true
    }

    private static func isLocal(_ url: URL) -> Bool {
        url.scheme == "http" && ["127.0.0.1", "localhost"].contains(url.host)
    }
}

private extension CharacterSet {
    static let urlUnreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.~")
}
