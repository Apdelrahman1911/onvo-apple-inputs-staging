import Foundation

public enum RoomMedium: String, Sendable, Codable { case text, voice }

/// Everything a member, moderator or host can ask of a room, apart from chat and leaving.
public enum RoomCommand: Sendable, Equatable {
    case ready(Bool)
    case lock(Bool)
    case listed(Bool)
    case approval(Bool)
    /// ISO alpha-2 codes for new players. Empty allows every country.
    case countries([String])
    case decide(request: String, approve: Bool)
    case role(member: String, String?)
    case mute(member: String, Bool, RoomMedium?)
    case moderator(member: String, Bool, [RoomPermission]?)
    case kick(member: String)
    case ban(member: String)
    case unban(member: String)
    case transfer(member: String)
    case chatEnabled(Bool)
    case voiceEnabled(Bool)
    case channels(RoomChannels)
    case assign(member: String, group: String?)
    case selectVoice(RoomVoiceChannel)
    case end
}

public enum RoomEvent: Sendable, Equatable {
    /// Any change of the room, including its connection. `closed` is always the last one.
    case snapshot(RoomSnapshot)
    case event(from: String, name: String, data: RawJSON, isPrivate: Bool)
    case signal(from: String, name: String, data: RawJSON)
    case chat(RoomChatMessage)
    case reaction(RoomChatReaction)
    /// A document of a room collection changed. Read it again; the value is not sent.
    case data(RoomDataChange)
    case release(ReleaseNotice)
}

/// One seat in a room. The connection resumes by itself; callers only see the status change.
public protocol RoomLink: AnyObject, Sendable {
    var id: String { get }
    /// In the order the room sent them. Made for one consumer. Ends after `closed`. Has every
    /// change that `snapshot()` shows. Only signals are dropped when nobody reads them.
    var events: AsyncStream<RoomEvent> { get }

    func snapshot() async -> RoomSnapshot
    func perform(_ command: RoomCommand) async throws
    /// - Parameter reply: the ID of the message it answers.
    func chat(_ text: String, to target: RoomChatTarget, reply: String?) async throws
    /// One emoji per seat and message. Nil takes it back. The readers are those of the message.
    func react(_ emoji: String?, to message: String, in target: RoomChatTarget) async throws
    /// A reliable game event. `to` is a seat, `@group` for the current group, or nil for everyone.
    /// `@group:<scope>` is refused when the player is in another group by then.
    func send(_ name: String, _ data: RawJSON, to: String?) async throws
    /// Only the host's writes are accepted.
    func setState(_ state: RawJSON, expecting version: Int?) async throws
    /// The latest value wins and may be lost. `sync` paces itself and rounds numbers to 32 bits.
    @discardableResult func signal(_ name: String, _ data: RawJSON, toGroup: Bool) async throws -> Bool
    @discardableResult func sync(_ name: String, _ data: RawJSON, toGroup: Bool) async throws -> Bool
    func documents(in collection: String) async throws -> any DocumentStore
    func voiceAccess() async throws -> RoomVoiceAccess
    /// Public profiles by seat. Guests and hidden players are absent.
    func people() async throws -> [RoomSeatProfile]
    /// Takes the whole room to another game of the Store. Only the host can. Everybody, the host
    /// too, then hears of it by the room closing with `game_changed`.
    func switchGame(to game: String) async throws
    /// After `game_changed`: takes this seat along to the game the room plays now.
    func follow() async throws -> RoomMove
    /// Tells a waiting reconnect to try now: the network path changed or the app came back.
    func reconnectNow() async
    func leave() async
}

/// A room that went on with another game, with this player already seated in it.
public struct RoomMove: Sendable {
    public let game: String
    /// The build the room plays. No other one can take part.
    public let version: Int
    public let link: any RoomLink

    public init(game: String, version: Int, link: any RoomLink) {
        self.game = game
        self.version = version
        self.link = link
    }
}

/// Progress while entering a room. Cancelling the task stops waiting and frees the place in line.
public enum RoomWait: Sendable, Equatable {
    /// All room servers are busy. The position in line.
    case queue(position: Int)
    /// The host has to let this player in.
    case approval(expiresAt: Date)
    /// The room is reachable but takes no more sockets right now.
    case capacity
}

/// The play service for one game and one identity. One grant is shared by every call.
public protocol PlayService: Sendable {
    /// False when the player has no account, so saves stay on the device.
    var hasAccount: Bool { get }
    /// Saves that follow the account. Nil without an account.
    var accountDocuments: (any DocumentStore)? { get }
    /// Documents the creator shares with every player. Read only. Nil in a preview.
    var sharedDocuments: (any DocumentStore)? { get }

    func me() async throws -> RoomPerson
    func rooms() async throws -> [RoomListing]
    func benefits() async throws -> RoomBenefits
    func info(room: String) async throws -> RoomListing
    func create(_ options: RoomOptions, progress: @escaping @Sendable (RoomWait) -> Void) async throws -> any RoomLink
    /// Also leads back to a seat this login still has there.
    func join(_ room: String, _ options: RoomJoinOptions, progress: @escaping @Sendable (RoomWait) -> Void) async throws -> any RoomLink
}

extension RoomLink {
    public func chat(_ text: String, to target: RoomChatTarget) async throws { try await chat(text, to: target, reply: nil) }
}
