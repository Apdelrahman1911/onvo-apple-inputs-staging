import Foundation
import OnvoPlay

/// Who is playing, for the play service and for the saves on this device.
protocol PlayAccount: PlayIdentity {
    /// The same for every sign-in of one person. Nil when signed out.
    func accountID() async -> String?
}

/// The app's own sign-in, as the game engine sees it.
actor MemberIdentity: PlayAccount {
    /// The rooms of the app ask with the same pass, see `APIClient`.
    let guestPass = GuestPass.shared
    private let authenticator: Authenticator
    /// The credentials behind the token handed out last, to tell whether it was already replaced.
    private var handedOut: RequestCredentials?

    init(authenticator: Authenticator) {
        self.authenticator = authenticator
    }

    /// The authenticator starts a new epoch with every sign-in and sign-out, and keeps it
    /// across token refreshes.
    func sessionID() async -> String? {
        let current = await authenticator.credentials()
        return current.access == nil ? nil : current.epoch.uuidString
    }

    func accessToken() async -> String? {
        let current = await authenticator.credentials()
        handedOut = current
        return current.access
    }

    func refreshAccessToken() async throws -> String? {
        let refused: RequestCredentials
        if let handedOut { refused = handedOut } else { refused = await authenticator.credentials() }
        guard refused.access != nil else { return nil }
        return try await authenticator.refreshAccessToken(for: refused)
    }

    func accountID() async -> String? {
        await authenticator.credentials().access.flatMap(AccessTokenClaims.init)?.sub
    }
}
