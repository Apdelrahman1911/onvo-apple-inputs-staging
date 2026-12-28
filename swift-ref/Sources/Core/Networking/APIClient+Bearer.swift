import Foundation

extension APIClient {
    /// For connections that this client does not open itself, such as the stream of a build chat.
    /// - Parameter refresh: the server refused the last one.
    func bearer(refresh: Bool) async throws -> String? {
        guard let tokens = tokenProvider else { return nil }
        let current = await tokens.freshCredentials()
        return refresh ? try await tokens.refreshAccessToken(for: current) : current.access
    }
}
