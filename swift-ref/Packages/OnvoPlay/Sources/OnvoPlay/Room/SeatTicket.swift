import Foundation

/// The right to one seat, usable once on the socket.
struct SeatTicket: Decodable, Sendable {
    let ticket: String
    let roomId: String
    /// The room worker, part of the subprotocol.
    let shard: String?
    /// 1 when this room speaks the binary movement form.
    let motion: Int?
    /// 1 when the host can take the room, with this seat, to another game.
    let handoff: Int?
    let renewAfterMs: Double?
    /// How long the service keeps the seat of a lost connection.
    let recoveryMs: Double?
    let socketUrl: String?
}

/// The way into the game a room went on with, for one seat that was in it.
struct SeatHandoff: Decodable, Sendable {
    let game: String
    let version: Int
    let generation: Int
    /// A grant for this seat and nothing else: it can neither make rooms nor read saves.
    let token: String

    /// A private build never runs in a room that others came to.
    var isValid: Bool { generation > 0 && RoomRules.isGameID(game) && !game.hasPrefix("link_") && !token.isEmpty }
}

/// The calls of a room that keep a seat alive. They stay on the grant it was entered with,
/// because the seat belongs to that grant.
struct SeatService: Sendable {
    let api: PlayAPI
    let grant: String
    let room: String

    func resume() async throws -> SeatTicket {
        try await call("/resume").decoded()
    }

    func people() async throws -> [RoomSeatProfile] {
        try await api.play("rooms/" + room + "/people", grant: grant).decoded()
    }

    /// Takes everybody to another game. `generation` is the one the host saw when they chose.
    func switchGame(to game: String, generation: Int) async throws {
        _ = try await call("/switch", [("game", RawJSON(game)), ("generation", RawJSON(generation))])
    }

    func handoff() async throws -> SeatHandoff {
        let next: SeatHandoff = try await call("/handoff").decoded()
        guard next.isValid else { throw PlayError.serviceUnavailable }
        return next
    }

    /// Returns when to renew the next time.
    func renew() async throws -> Double? {
        struct Renewal: Decodable { let renewAfterMs: Double? }
        return try await call("/renew").decoded(as: Renewal.self).renewAfterMs
    }

    /// - Parameter isCurrent: false once a group collection belongs to an older group.
    func documents(_ collection: String, scope: String? = nil,
                   isCurrent: (@Sendable () async -> Bool)? = nil) -> any DocumentStore {
        let path = "rooms/" + room + "/storage/" + collection
        return RemoteDocuments { [api, grant] suffix, method, body in
            if let isCurrent, await !isCurrent() { throw PlayError("group_changed") }
            let answer = try await api.play(path + suffix + (scope.map { "?scope=" + $0 } ?? ""), method: method, body: body, grant: grant)
            if let isCurrent, await !isCurrent() { throw PlayError("group_changed") }
            return answer
        }
    }

    private func call(_ action: String, _ fields: [(String, RawJSON?)] = []) async throws -> RawJSON {
        try await api.play("rooms/" + room + action, body: .object(fields), grant: grant)
    }
}
