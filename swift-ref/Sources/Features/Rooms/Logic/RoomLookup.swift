import Foundation
import OnvoPlay

/// Asks the room service about one room, also a private one that no list shows.
///
/// The service wants a grant for the game instead of the member's own token. The app's
/// client gets the grant with the sign-in it already has; a second client only ever sees
/// the grant.
@MainActor
final class RoomLookup {
    private struct Door {
        let client: APIClient
        /// The client holds it weakly.
        let bearer: GrantBearer
    }

    private let api: OnvoAPI
    private let makeClient: () -> APIClient
    private var doors: [String: Door] = [:]

    init(api: OnvoAPI, makeClient: @escaping () -> APIClient = { APIClient() }) {
        self.api = api
        self.makeClient = makeClient
    }

    func info(_ room: String, of game: Game, isMember: Bool) async throws -> RoomListing {
        do {
            return try await ask(room, of: game, isMember: isMember)
        } catch let error as APIError where error.httpStatus == 401 {
            // The grant is over. The service checks it before anything else, so asking again is safe.
            doors[game.id] = nil
            return try await ask(room, of: game, isMember: isMember)
        }
    }

    private func ask(_ room: String, of game: Game, isMember: Bool) async throws -> RoomListing {
        let door: Door
        if let open = doors[game.id] { door = open } else {
            door = try await open(game, isMember: isMember)
            doors[game.id] = door
        }
        return try await door.client.request(.post("play/\(game.id)/rooms/\(room)/info", body: [String: String]()))
    }

    private func open(_ game: Game, isMember: Bool) async throws -> Door {
        struct Release: Encodable { let version: Int }
        struct Grant: Decodable { let token: String }
        let release = Release(version: game.version)
        let grant: Grant = isMember
            ? try await api.client.request(.post("play/\(game.id)/account", body: release))
            : try await api.client.requestAsGuest(.post("play/\(game.id)/guest", body: release, auth: .none))
        let bearer = GrantBearer(token: grant.token)
        let client = makeClient()
        await client.setTokenProvider(bearer)
        return Door(client: client, bearer: bearer)
    }
}

/// Signs requests with one grant. It can not be renewed here, only replaced.
private final class GrantBearer: TokenProviding {
    private let grant: RequestCredentials

    init(token: String) { grant = RequestCredentials(epoch: UUID(), access: token, guest: nil, scope: nil) }

    func credentials() async -> RequestCredentials { grant }
    func refreshAccessToken(for original: RequestCredentials) async throws -> String? { nil }
    func handleAuthFailure(for original: RequestCredentials) async {}
}
