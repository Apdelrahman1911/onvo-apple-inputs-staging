import Foundation

/// Signs the requests of one visit: from the start as a guest, through signing in, until that
/// login ends.
///
/// Work outlives screens. An upload goes on, a message waits for the network, and a post is sent
/// after its pictures. All of it uses the client of the visit it began in. Once the visit is over
/// that client sends nothing more, so nothing can go out in the name of whoever signs in next.
final class VisitTokens: TokenProviding, @unchecked Sendable {
    private let login: any TokenProviding
    private let lock = NSLock()
    private var isOver = false

    init(_ login: any TokenProviding) { self.login = login }

    func end() { lock.withLock { isOver = true } }

    private var hasEnded: Bool { lock.withLock { isOver } }

    /// Never the same twice, so `APIClient` takes every request for one of an older login.
    private var nobody: RequestCredentials { RequestCredentials(epoch: UUID(), access: nil, guest: nil, scope: nil) }

    func credentials() async -> RequestCredentials {
        let current = await login.credentials()
        return hasEnded ? nobody : current
    }

    func freshCredentials() async -> RequestCredentials {
        guard !hasEnded else { return nobody }
        let current = await login.freshCredentials()
        return hasEnded ? nobody : current
    }

    func refreshAccessToken(for original: RequestCredentials) async throws -> String? {
        guard !hasEnded else { throw CancellationError() }
        return try await login.refreshAccessToken(for: original)
    }

    func handleAuthFailure(for original: RequestCredentials) async {
        if !hasEnded { await login.handleAuthFailure(for: original) }
    }

    func regionRefused() async {
        if !hasEnded { await login.regionRefused() }
    }
}
