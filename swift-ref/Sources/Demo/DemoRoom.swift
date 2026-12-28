#if DEBUG
import Foundation
import OnvoPlay

/// A room without a server: friends who are already there, write a few lines and talk.
actor DemoRoom: RoomLink {
    static let me = "0000000000000000d000"
    static let friends = (1...4).map { "0000000000000000d00\($0)" }

    nonisolated let id: String
    nonisolated let events: AsyncStream<RoomEvent>
    private nonisolated let output: AsyncStream<RoomEvent>.Continuation
    private var room: RoomSnapshot
    private var talk: Task<Void, Never>?
    private let lookUp: @Sendable () async throws -> [RoomSeatProfile]
    /// The game this room goes on with.
    private var next: String?

    init(_ listing: RoomListing, me: RoomMember, friends count: Int, isHost: Bool, chat: Bool, voice: Bool,
         people: @escaping @Sendable () async throws -> [RoomSeatProfile]) {
        lookUp = people
        id = listing.id
        (events, output) = AsyncStream.makeStream()
        let friends = Self.friends.prefix(count).map { RoomMember(id: $0, ownerId: $0, ready: $0 != Self.friends[2]) }
        var listing = listing
        listing.occupied = friends.count + 1
        listing.playing = listing.occupied
        listing.capacity = max(listing.capacity, listing.occupied)
        room = RoomSnapshot(listing: listing, policy: RoomPolicy(voiceIncluded: true, tier: "plus"), chat: chat, takesReactions: true,
                            voiceAvailable: true, voice: voice,
                            audience: RoomAudience(roomChat: chat, direct: chat, canChat: chat, voice: voice ? .room : nil, canSpeak: voice),
                            hostID: isHost ? me.id : friends.first?.id ?? me.id, members: friends + [me], selfID: me.id)
        room.voiceInstance = "demo"
        if isHost { room.switchCapacity = 8 }
        if chat { Task { await start() } }
    }

    /// The same room in its next game.
    private init(_ room: RoomSnapshot, people: @escaping @Sendable () async throws -> [RoomSeatProfile]) {
        id = room.id
        (events, output) = AsyncStream.makeStream()
        self.room = room
        lookUp = people
    }

    func snapshot() -> RoomSnapshot { room }
    func people() async throws -> [RoomSeatProfile] { try await lookUp() }

    // MARK: Another game

    func switchGame(to game: String) {
        next = game
        room.keepsVoice = true
        end(reason: PlayError.gameChanged.code)
    }

    func follow() async throws -> RoomMove {
        struct Card: Decodable { let version: Int }
        guard let next, let card: Card = try? DemoServer.shared.value("/games/" + next) else { throw PlayError.offline }
        // Long enough to see what everybody sees meanwhile.
        try? await Task.sleep(for: .seconds(1.6))
        var room = room
        room.generation += 1
        room.status = .connected
        room.reason = nil
        room.keepsVoice = false
        return RoomMove(game: next, version: card.version, link: DemoRoom(room, people: lookUp))
    }

    // MARK: Chat

    private static let lines: [(friend: Int, en: String, ar: String)] = [
        (0, "you made it", "وصلت أخيرًا"),
        (1, "one more and i’m passing you", "لفة أخيرة وأسبقك"),
        (0, "you said that last time", "قلتها المرة الماضية"),
        (2, "wait for me 😂", "انتظروني 😂"),
        (3, "one more round after this?", "جولة ثانية بعدها؟"),
    ]

    private func start() {
        talk = Task { [output, seats = Set(room.members.map(\.id))] in
            for (number, line) in Self.lines.enumerated() {
                // The first one waits until the names are known.
                guard (try? await Task.sleep(for: .seconds(1.4))) != nil else { return }
                let friend = Self.friends[line.friend]
                guard seats.contains(friend) else { continue }
                output.yield(.chat(RoomChatMessage(id: "demo-\(number)", from: friend, text: DemoWords.say(line.en, line.ar), target: .room,
                                                   reply: number == 2 ? "demo-1" : nil)))
                if number == 1 { output.yield(.reaction(RoomChatReaction(message: "demo-0", from: friend, emoji: "\u{1F525}", target: .room))) }
            }
        }
    }

    func chat(_ text: String, to target: RoomChatTarget, reply: String?) {
        output.yield(.chat(RoomChatMessage(id: UUID().uuidString, from: room.selfID, text: text, target: target, reply: reply)))
    }

    func react(_ emoji: String?, to message: String, in target: RoomChatTarget) {
        output.yield(.reaction(RoomChatReaction(message: message, from: room.selfID, emoji: emoji, target: target)))
    }

    // MARK: Changes

    func perform(_ command: RoomCommand) throws {
        switch command {
        case .ready(let isReady): change(room.selfID) { $0.ready = isReady }
        case .lock(let isLocked): room.listing.locked = isLocked
        case .listed(let isListed): room.listing.listed = isListed
        case .approval(let isNeeded): room.listing.requiresApproval = isNeeded
        case .countries(let codes): room.listing.allowedCountries = codes
        case .kick(let seat), .ban(let seat): room.members.removeAll { $0.id == seat }
        case .transfer(let seat): room.hostID = seat
        case .end: return end(reason: "ended")
        default: throw PlayError("unavailable")
        }
        output.yield(.snapshot(room))
    }

    private func change(_ seat: String, _ edit: (inout RoomMember) -> Void) {
        if let index = room.members.firstIndex(where: { $0.id == seat }) { edit(&room.members[index]) }
    }

    private func end(reason: String?) {
        talk?.cancel()
        room.status = .closed
        room.reason = reason
        output.yield(.snapshot(room))
        output.finish()
    }

    func leave() { end(reason: nil) }

    // MARK: What the recorded game does not use

    func setState(_ state: RawJSON, expecting version: Int?) {
        room.state = state
        room.version += 1
        output.yield(.snapshot(room))
    }

    func send(_ name: String, _ data: RawJSON, to: String?) {}
    func signal(_ name: String, _ data: RawJSON, toGroup: Bool) -> Bool { true }
    func sync(_ name: String, _ data: RawJSON, toGroup: Bool) -> Bool { true }
    func documents(in collection: String) throws -> any DocumentStore { throw PlayError("storage_unavailable") }
    func reconnectNow() {}

    /// For `DemoVoice`, which connects to nothing.
    func voiceAccess() throws -> RoomVoiceAccess {
        try JSONDecoder().decode(RoomVoiceAccess.self, from: Data(#"{"url":"demo","token":"demo","revision":0,"publish":true}"#.utf8))
    }
}
#endif
