import Foundation
import OnvoPlay

/// Where a shared room is now. Its host can take it to another game.
struct SharedRoom: Decodable, Sendable {
    let game: String
    let version: Int
    let room: Room
}

/// Rooms seen from outside: finding them, opening one and looking after it. Playing in one
/// belongs to the player.
struct RoomsAPI: Sendable {
    let client: APIClient

    /// Public rooms of up to 24 games, in the order of the server. See `RoomEntry.arranged`.
    func directory(_ games: [String]) async throws -> [RoomEntry] {
        let games = games.filter(GameID.isValid).prefix(GameLimits.directoryGames)
        guard !games.isEmpty else { return [] }
        return try await rows(.get("games/rooms/directory", query: ["games": games.joined(separator: ",")]))
    }

    func list(_ game: String) async throws -> [Room] {
        try await rows(.get("games/\(game)/rooms"))
    }

    /// A shared public room with the game it plays by now. Nil when it is closed, private or hidden from
    /// this member.
    /// - Parameter version: the build of `game` that the room was shared with.
    func listing(_ room: String, game: String, version: Int) async throws -> SharedRoom? {
        try await client.request(.get("games/\(game)/rooms/\(room)/listing", query: ["version": String(version)]), as: SharedRoom?.self)
    }

    private func rows<Row: Decodable & Sendable>(_ endpoint: Endpoint) async throws -> [Row] {
        try await client.request(endpoint, as: [Readable<Row>].self).compactMap(\.value)
    }

    /// The public room a member is in. Nil also when they hide it or are not visible to the viewer.
    func room(ofMember id: String) async throws -> ProfileRoom? {
        try await client.request(.get("users/\(id)/room"), as: ProfileRoom?.self)
    }

    // MARK: Opening a room

    /// What this member's plan allows in a room of this game.
    func benefits(_ game: String) async throws -> RoomBenefits {
        try await client.request(.get("games/\(game)/rooms/benefits"))
    }

    /// Holds the host's seat for a short time. The player then enters it.
    func prepare(_ game: String, _ options: RoomOptions) async throws -> PreparedRoom {
        try await client.request(.post("games/\(game)/rooms", body: options))
    }

    // MARK: Looking after a room

    /// For the host and moderators.
    func roster(_ room: String, game: String) async throws -> RoomRoster {
        try await client.request(.get("games/\(game)/rooms/\(room)"))
    }

    func control(_ room: String, game: String, _ command: RoomCommand) async throws {
        try await client.send(.post("games/\(game)/rooms/\(room)/control", body: try RoomControlBody(command)))
    }
}
