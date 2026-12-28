import Foundation

/// Who is playing. Implemented by the app on top of its sign-in state.
public protocol PlayIdentity: Sendable {
    /// Stays the same while one account is signed in, across token refreshes. Nil when signed out.
    func sessionID() async -> String?
    func accessToken() async -> String?
    /// A new access token after the service refused the old one.
    func refreshAccessToken() async throws -> String?
    /// Shown to the service only while nobody is signed in.
    var guestPass: GuestPass { get }
}

/// The play service over HTTPS and one socket. The member's own token is only ever
/// exchanged for a grant that is limited to this game; the grant never leaves this type.
public final class PlayClient: PlayService {
    public let hasAccount: Bool
    public let accountDocuments: (any DocumentStore)?
    public let sharedDocuments: (any DocumentStore)?

    private let api: PlayAPI
    private let grants: PlayGrants
    private let environment: PlayEnvironment

    /// - Parameters:
    ///   - api: base of the ONVO API, ending in `/v3`. HTTPS, or HTTP on the loopback address.
    ///   - sessionID: the sign-in this player was opened with. Every call fails with
    ///     `session_changed` once another account is signed in.
    public convenience init(game: PlayGame, api: URL, sessionID: String?, identity: any PlayIdentity) throws {
        try self.init(game: game, api: api, sessionID: sessionID, identity: identity, environment: .live())
    }

    init(game: PlayGame, api: URL, sessionID: String?, identity: any PlayIdentity, environment: PlayEnvironment) throws {
        let api = PlayAPI(endpoint: try PlayEndpoint(api: api, game: game.id), transport: environment.transport)
        let grants = PlayGrants(api: api, version: game.version, sessionID: sessionID, identity: identity, time: environment.time)
        self.api = api
        self.grants = grants
        self.environment = environment
        hasAccount = sessionID != nil
        // A private build must not touch the saves of the published game.
        accountDocuments = game.isPreview || sessionID == nil ? nil : RemoteDocuments { suffix, method, body in
            let answer = try await grants.use { try await api.play("storage" + suffix, method: method, body: body, grant: $0) }
            try await grants.checkSession()
            return answer
        }
        sharedDocuments = game.isPreview ? nil : RemoteDocuments(isReadOnly: true) { suffix, method, body in
            try await api.call(api.endpoint.shared(suffix), method: method, body: body)
        }
    }

    public func me() async throws -> RoomPerson {
        guard hasAccount else { throw PlayError("account_required") }
        return try await get("me")
    }

    public func rooms() async throws -> [RoomListing] {
        try await get("rooms")
    }

    public func benefits() async throws -> RoomBenefits {
        try await get("benefits")
    }

    public func info(room: String) async throws -> RoomListing {
        guard RoomRules.isRoomID(room) else { throw PlayError("invalid_room") }
        return try await get("rooms/" + room + "/info", body: .object([]))
    }

    public func create(_ options: RoomOptions, progress: @escaping @Sendable (RoomWait) -> Void) async throws -> any RoomLink {
        try await naming(options, \.guestName) { try await self.enter(.create, options: RawJSON(encoding: $0), progress: progress) }
    }

    public func join(_ room: String, _ options: RoomJoinOptions, progress: @escaping @Sendable (RoomWait) -> Void) async throws -> any RoomLink {
        guard RoomRules.isRoomID(room) else { throw PlayError("invalid_room") }
        do {
            return try await naming(options, \.guestName) {
                try await self.enter(.join(room), options: RawJSON(encoding: $0), progress: progress)
            }
        } catch let refusal as PlayError where refusal.code == "already_joined" && hasAccount {
            do {
                return try await resume(room)
            } catch let other as PlayError where !["cancelled", PlayError.gameChanged.code, PlayError.sessionChanged.code].contains(other.code) {
                // The seat is in use, on another device for example.
                throw refusal
            }
        }
    }

    /// The room changed its game while this login was away. The seat from before is still theirs, and
    /// only the way of everybody who moved leads to it.
    private func resume(_ room: String) async throws -> any RoomLink {
        try await seated {
            let move = try await SeatMover(service: SeatService(api: self.api, grant: $0, room: room), environment: self.environment).move()
            guard move.game == self.api.endpoint.game else {
                Task { await move.link.leave() }
                throw PlayError.gameChanged
            }
            return move.link
        }
    }

    /// Older servers refuse a request with a field they do not know, before they do anything with
    /// it. There the seat gets its usual label. A name that is not allowed has a code of its own.
    private func naming<Options: Sendable>(_ options: Options, _ name: WritableKeyPath<Options, String?>,
                                           _ enter: (Options) async throws -> any RoomLink) async throws -> any RoomLink {
        do {
            return try await enter(options)
        } catch let refusal as PlayError where refusal.code == "validation_failed" && refusal.status != nil && options[keyPath: name] != nil {
            var plain = options
            plain[keyPath: name] = nil
            return try await enter(plain)
        }
    }

    private func get<Value: Decodable & Sendable>(_ path: String, body: RawJSON? = nil) async throws -> Value {
        let answer = try await grants.use { [api] in try await api.play(path, body: body, grant: $0) }
        try await grants.checkSession()
        return try answer.decoded()
    }

    private func enter(_ door: RoomAdmission.Door, options: RawJSON, progress: @escaping @Sendable (RoomWait) -> Void) async throws -> any RoomLink {
        try await seated { [api, environment] grant in
            try await RoomAdmission(api: api, grant: grant, environment: environment, progress: progress).enter(door, options: options)
        }
    }

    private func seated(_ enter: @Sendable (String) async throws -> any RoomLink) async throws -> any RoomLink {
        let room = try await grants.use(enter)
        do {
            // Waiting can take minutes. The seat must not outlive the sign-in or the wish to play.
            try await grants.checkSession()
            guard !Task.isCancelled else { throw PlayError.cancelled }
            return room
        } catch {
            Task { await room.leave() }
            throw error
        }
    }
}
