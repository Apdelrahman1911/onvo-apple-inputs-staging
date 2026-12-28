import Foundation

/// The room as this seat sees it. A value: every change produces a new one.
public struct RoomSnapshot: Sendable, Equatable, Identifiable {
    public enum Status: String, Sendable { case connected, reconnecting, closed }

    public var listing: RoomListing
    public var policy: RoomPolicy?
    public var rates: RoomRates?
    public var collections: [RoomCollection]
    /// People waiting for approval. Empty unless this seat may admit them.
    public var requests: [RoomJoinRequest]
    public var chat: Bool
    /// The service takes replies and reactions. Older ones do not.
    public var takesReactions: Bool
    public var voiceAvailable: Bool
    public var voice: Bool
    /// Changes when the media room is replaced. Voice reconnects with a new grant.
    public var voiceRevision: Int
    public var channels: RoomChannels
    public var audience: RoomAudience
    /// Seats the host has banned. Only the host receives them.
    public var banned: [String]
    public var hostID: String
    /// UTC milliseconds until which the seat of an absent host is held.
    public var hostReturnAt: Double?
    public var members: [RoomMember]
    /// The game's own world, opaque to the app.
    public var state: RawJSON
    public var version: Int
    public var selfID: String
    public var status: Status
    /// Why the room closed.
    public var reason: String?
    /// How often the host changed the game of this room.
    public var generation = 0
    /// Only for the host: the seats of the room without the limit of the current game. Older servers
    /// leave it out, and their rooms stay with their game.
    public var switchCapacity: Int?
    /// The host made this room, so their membership is the one that counts. Absent for hidden hosts.
    public var hasCreatorHost: Bool?
    /// The media room. A new one means new connections, also when the revision stays.
    public var voiceInstance: String?
    /// Set on a room that closed because its game changed, when this seat may talk on meanwhile.
    public var keepsVoice = false

    public init(listing: RoomListing, policy: RoomPolicy? = nil, rates: RoomRates? = nil, collections: [RoomCollection] = [],
                requests: [RoomJoinRequest] = [], chat: Bool = true, takesReactions: Bool = false, voiceAvailable: Bool = false, voice: Bool = false,
                voiceRevision: Int = 0, channels: RoomChannels = RoomChannels(), audience: RoomAudience = RoomAudience(),
                banned: [String] = [], hostID: String, hostReturnAt: Double? = nil, members: [RoomMember],
                state: RawJSON = .null, version: Int = 0, selfID: String, status: Status = .connected, reason: String? = nil) {
        self.listing = listing
        self.policy = policy
        self.rates = rates
        self.collections = collections
        self.requests = requests
        self.chat = chat
        self.takesReactions = takesReactions
        self.voiceAvailable = voiceAvailable
        self.voice = voice
        self.voiceRevision = voiceRevision
        self.channels = channels
        self.audience = audience
        self.banned = banned
        self.hostID = hostID
        self.hostReturnAt = hostReturnAt
        self.members = members
        self.state = state
        self.version = version
        self.selfID = selfID
        self.status = status
        self.reason = reason
    }

    public var id: String { listing.id }
    public var name: String { listing.name }
    public var me: RoomMember? { member(selfID) }
    public var isHost: Bool { hostID == selfID }
    /// This player can take everybody to another game.
    public var canSwitchGame: Bool { isHost && status == .connected && switchCapacity != nil && me?.guest == false }
    /// Players with a seat, connected or held.
    public var seats: [RoomMember] { members.filter { !$0.spectator } }
    public var connectedPlayers: Int { members.reduce(0) { $0 + ($1.connected && !$1.spectator ? 1 : 0) } }
    /// Voice is on and this seat belongs to an audio channel.
    public var isAudible: Bool { voice && audience.voice != nil }

    public func member(_ seat: String) -> RoomMember? { members.first { $0.id == seat } }
    public func can(_ permission: RoomPermission) -> Bool { isHost || audience.permissions.contains(permission) }
}
