import Foundation
import OnvoPlay

/// What the player gets in demo mode in place of the play service, the CDN and the voice service.
/// Everything here is nil outside of it, and in every release build.
enum DemoPlay {
    /// A login without tokens, for the rights of a member.
    static var account: (any PlayAccount)? {
        #if DEBUG
        if DemoMode.isActive { return DemoAccount() }
        #endif
        return nil
    }

    static func service(for game: PlayGame) -> (any PlayService)? {
        #if DEBUG
        if DemoMode.isActive { return DemoPlayService(game: game) }
        #endif
        return nil
    }

    /// A recorded game: `Tests/DemoData/games/<id>.js`.
    /// - Throws: `missing` for all others, because a download would leave the device.
    static func content(of game: String) throws -> GameContent? {
        #if DEBUG
        if DemoMode.isActive {
            // One game is recorded. A room that goes on with another one plays it once more.
            guard let bundle = DemoServer.shared.game(game) ?? DemoServer.shared.game(DemoMode.game) else { throw PlayError("missing") }
            return .bundle(bundle)
        }
        #endif
        return nil
    }

    @MainActor static var voice: (any VoiceTransport)? {
        #if DEBUG
        if DemoMode.isActive { return DemoVoice() }
        #endif
        return nil
    }
}

#if DEBUG
private struct DemoAccount: PlayAccount {
    private var id: String? { DemoMode.user == .member ? "demo" : nil }
    var guestPass: GuestPass { .shared }

    func sessionID() async -> String? { id }
    func accountID() async -> String? { id }
    func accessToken() async -> String? { nil }
    func refreshAccessToken() async throws -> String? { nil }
}

/// Rooms and people from the recordings. Entering a room leads into a `DemoRoom`.
struct DemoPlayService: PlayService {
    let game: PlayGame
    var hasAccount: Bool { DemoMode.user == .member }
    var accountDocuments: (any DocumentStore)? { nil }
    var sharedDocuments: (any DocumentStore)? { nil }

    func me() async throws -> RoomPerson {
        struct Status: Decodable { let user: RoomPerson }
        return try (DemoServer.shared.value("/auth/status") as Status).user
    }

    private func people() async throws -> [RoomSeatProfile] {
        var rows: [[String: Any]] = []
        for (seat, person) in zip(DemoRoom.friends, friends) { rows.append(["seat": seat, "profile": try Self.json(person)]) }
        if hasAccount { rows.append(["seat": DemoRoom.me, "profile": try Self.json(try await me())]) }
        return try JSONDecoder().decode([RoomSeatProfile].self, from: JSONSerialization.data(withJSONObject: rows))
    }

    func rooms() async throws -> [RoomListing] { try DemoServer.shared.value("/games/\(game.id)/rooms") }
    func benefits() async throws -> RoomBenefits { try DemoServer.shared.value("/games/\(game.id)/rooms/benefits") }

    func info(room: String) async throws -> RoomListing {
        guard let found = try await rooms().first(where: { $0.id == room }) else { throw PlayError("missing", status: 404) }
        return found
    }

    func create(_ options: RoomOptions, progress: @escaping @Sendable (RoomWait) -> Void) async throws -> any RoomLink {
        let listing = RoomListing(id: "demo-room", name: options.name ?? game.title, capacity: options.capacity ?? 8,
                                  occupied: 1, playing: 1, listed: options.listed ?? true,
                                  requiresApproval: options.requiresApproval ?? false, requiresCode: options.code != nil)
        return DemoRoom(listing, me: seat(isHidden: options.anonymous, name: options.guestName), friends: friends.count, isHost: true,
                        chat: options.chat ?? true, voice: options.voice ?? true, people: people)
    }

    func join(_ room: String, _ options: RoomJoinOptions, progress: @escaping @Sendable (RoomWait) -> Void) async throws -> any RoomLink {
        let listing = try await info(room: room)
        // One seat stays free, so that there is still somebody to invite.
        return DemoRoom(listing, me: seat(isHidden: options.anonymous, name: options.guestName),
                        friends: min(friends.count, max(1, listing.capacity - 2)), isHost: false, chat: true, voice: true, people: people)
    }

    private func seat(isHidden: Bool?, name: String?) -> RoomMember {
        RoomMember(id: DemoRoom.me, guest: !hasAccount, anonymous: isHidden, guestName: name, ownerId: DemoRoom.me)
    }

    /// Whoever of them was recorded.
    private var friends: [RoomPerson] {
        let found = ["maya", "leo", "sana", "tariq", "kenji", "ava", "nour", "yuna"].lazy
            .compactMap { try? DemoServer.shared.value("/users/" + $0) as RoomPerson }
        return Array(found.prefix(DemoRoom.friends.count))
    }

    private static func json(_ person: RoomPerson) throws -> Any {
        try JSONSerialization.jsonObject(with: JSONEncoder().encode(person))
    }
}
#endif
