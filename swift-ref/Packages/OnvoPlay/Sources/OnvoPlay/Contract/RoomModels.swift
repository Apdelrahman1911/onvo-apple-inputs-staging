import Foundation

// Wire types of the play protocol, v1. Property names follow the service.

public enum RoomPermission: String, Sendable, Codable, CaseIterable {
    case admit, lock, mute, kick, ban, assign
}

public struct RoomGroup: Sendable, Hashable, Codable, Identifiable {
    public var id: String
    public var label: String

    public init(id: String, label: String) {
        self.id = id
        self.label = label
    }
}

public struct RoomChannels: Sendable, Hashable, Codable {
    public enum Chat: String, Sendable, Codable { case room, group, both }
    public enum Voice: String, Sendable, Codable { case room, group, choice }

    public var groups: [RoomGroup]
    public var chat: Chat
    public var voice: Voice
    public var direct: Bool
    /// Hearing distance in game units. Absent when distance does not matter.
    public var range: Double?

    public init(groups: [RoomGroup] = [], chat: Chat = .room, voice: Voice = .room, direct: Bool = false, range: Double? = nil) {
        self.groups = groups
        self.chat = chat
        self.voice = voice
        self.direct = direct
        self.range = range
    }
}

public enum RoomVoiceChannel: String, Sendable, Codable { case room, group }

/// What this seat may do right now. Private groups never appear in the roster.
public struct RoomAudience: Sendable, Hashable, Codable {
    public var managed: Bool
    public var group: RoomGroup?
    /// Changes with every group change. Group traffic from an older scope is refused.
    public var scope: String?
    public var roomChat: Bool
    public var groupChat: Bool
    public var direct: Bool
    public var canChat: Bool
    public var voice: RoomVoiceChannel?
    public var canSpeak: Bool
    public var permissions: [RoomPermission]
    /// The game runs on server rules only, so the page may not send events.
    public var rulesOnly: Bool

    public init(managed: Bool = false, group: RoomGroup? = nil, scope: String? = nil, roomChat: Bool = true,
                groupChat: Bool = false, direct: Bool = true, canChat: Bool = true, voice: RoomVoiceChannel? = nil,
                canSpeak: Bool = false, permissions: [RoomPermission] = [], rulesOnly: Bool = false) {
        self.managed = managed
        self.group = group
        self.scope = scope
        self.roomChat = roomChat
        self.groupChat = groupChat
        self.direct = direct
        self.canChat = canChat
        self.voice = voice
        self.canSpeak = canSpeak
        self.permissions = permissions
        self.rulesOnly = rulesOnly
    }
}

public struct RoomMember: Sendable, Hashable, Codable, Identifiable {
    /// The seat. New in every room.
    public var id: String
    public var country: String?
    /// Optional public detail for a named seat. Never infer it from the player name.
    public var gender: String?
    var sharedGender: String? {
        guard !guest, anonymous != true, gender == "male" || gender == "female" else { return nil }
        return gender
    }
    public var guest: Bool
    public var anonymous: Bool?
    /// Chosen for this room by a guest or by someone who hides their account. Newer servers have it.
    public var guestName: String?
    /// The same person keeps one owner ID in this room across seats.
    public var ownerId: String
    public var spectator: Bool
    public var role: String?
    public var connected: Bool
    public var ready: Bool
    public var muted: Bool
    public var moderator: Bool
    public var textMuted: Bool
    public var voiceMuted: Bool
    public var group: String?
    public var permissions: [RoomPermission]

    public init(id: String, country: String? = nil, gender: String? = nil, guest: Bool = false, anonymous: Bool? = nil, guestName: String? = nil, ownerId: String = "",
                spectator: Bool = false, role: String? = nil, connected: Bool = true, ready: Bool = false,
                muted: Bool = false, moderator: Bool = false, textMuted: Bool = false, voiceMuted: Bool = false,
                group: String? = nil, permissions: [RoomPermission] = []) {
        self.id = id
        self.country = country
        self.gender = gender
        self.guest = guest
        self.anonymous = anonymous
        self.guestName = guestName
        self.ownerId = ownerId
        self.spectator = spectator
        self.role = role
        self.connected = connected
        self.ready = ready
        self.muted = muted
        self.moderator = moderator
        self.textMuted = textMuted
        self.voiceMuted = voiceMuted
        self.group = group
        self.permissions = permissions
    }

    /// Only seats without a public profile have one.
    public var nickname: String? { guest || anonymous == true ? guestName.flatMap { $0.isEmpty ? nil : $0 } : nil }
}

/// A room as strangers see it.
public struct RoomListing: Sendable, Hashable, Codable, Identifiable {
    public var id: String
    public var name: String
    public var capacity: Int
    public var occupied: Int
    /// Connected players, without spectators and held seats.
    public var playing: Int
    public var listed: Bool
    public var requiresApproval: Bool
    public var requiresCode: Bool
    public var locked: Bool
    public var allowGuests: Bool?
    public var creatorCountry: String?
    public var allowedCountries: [String]
    /// Only this login can take back a prepared or disconnected host seat.
    public var claimOwner: Bool?
    public var hostReturnAt: Double?
    /// The seat that waits for its owner was reserved without their profile.
    public var claimAnonymous: Bool?
    /// The nickname of that seat.
    public var guestName: String?
    /// The game the room went on with, and its build. Absent while it still plays the first one.
    public var game: String?
    public var version: Int?
    /// This login still has a seat there, from before the game changed.
    public var resumeGame: Bool?

    public init(id: String, name: String, capacity: Int, occupied: Int, playing: Int, listed: Bool = true,
                requiresApproval: Bool = false, requiresCode: Bool = false, locked: Bool = false,
                allowGuests: Bool? = nil, creatorCountry: String? = nil, allowedCountries: [String] = [],
                claimOwner: Bool? = nil, hostReturnAt: Double? = nil, claimAnonymous: Bool? = nil, guestName: String? = nil) {
        self.id = id
        self.name = name
        self.capacity = capacity
        self.occupied = occupied
        self.playing = playing
        self.listed = listed
        self.requiresApproval = requiresApproval
        self.requiresCode = requiresCode
        self.locked = locked
        self.allowGuests = allowGuests
        self.creatorCountry = creatorCountry
        self.allowedCountries = allowedCountries
        self.claimOwner = claimOwner
        self.hostReturnAt = hostReturnAt
        self.claimAnonymous = claimAnonymous
        self.guestName = guestName
    }
}

public struct RoomJoinRequest: Sendable, Hashable, Codable, Identifiable {
    public var id: String
    public var member: String
    public var country: String?
    public var guest: Bool
    public var anonymous: Bool?
    public var guestName: String?
    public var spectator: Bool
    /// UTC milliseconds.
    public var expiresAt: Double

    public init(id: String, member: String, country: String? = nil, guest: Bool = false, anonymous: Bool? = nil,
                guestName: String? = nil, spectator: Bool = false, expiresAt: Double) {
        self.id = id
        self.member = member
        self.country = country
        self.guest = guest
        self.anonymous = anonymous
        self.guestName = guestName
        self.spectator = spectator
        self.expiresAt = expiresAt
    }
}

public struct RoomRates: Sendable, Hashable, Codable {
    public var playerHz: Double
    public var roomHz: Double
    public var playerEvents: Double
    public var roomEvents: Double

    public init(playerHz: Double, roomHz: Double, playerEvents: Double, roomEvents: Double) {
        self.playerHz = playerHz
        self.roomHz = roomHz
        self.playerEvents = playerEvents
        self.roomEvents = roomEvents
    }
}

public struct RoomPolicy: Sendable, Hashable, Codable {
    public var voiceIncluded: Bool
    public var tier: String
    /// UTC milliseconds, or nil without a scheduled end.
    public var expiresAt: Double?
    public var audioBitrate: Int
    public var warningSeconds: Double

    public init(voiceIncluded: Bool, tier: String, expiresAt: Double? = nil, audioBitrate: Int = 40_000, warningSeconds: Double = 300) {
        self.voiceIncluded = voiceIncluded
        self.tier = tier
        self.expiresAt = expiresAt
        self.audioBitrate = audioBitrate
        self.warningSeconds = warningSeconds
    }
}

public struct RoomBenefits: Sendable, Hashable, Codable {
    public var tier: String
    public var audioBitrate: Int
    public var voiceIncluded: Bool
    public var hostedRooms: Int
    public var playSessions: Int
    public var lifetimeSeconds: Double?
    public var prioritySeconds: Double
    public var rates: RoomRates
}

public struct RoomCollection: Sendable, Hashable, Codable {
    public enum Writers: String, Sendable, Codable { case owner, all, host, player, group }
    public var name: String
    public var write: Writers

    public init(name: String, write: Writers) {
        self.name = name
        self.write = write
    }
}

/// The public profile behind a seat. Anonymous players and guests have none.
/// The business that a person belongs to.
public struct RoomAffiliation: Sendable, Hashable, Codable {
    public var id: String
    public var username: String
    public var displayName: String?
    public var avatarUrl: String?

    enum CodingKeys: String, CodingKey {
        case id, username
        case displayName = "display_name"
        case avatarUrl = "avatar_url"
    }

    public init(id: String, username: String, displayName: String? = nil, avatarUrl: String? = nil) {
        (self.id, self.username, self.displayName, self.avatarUrl) = (id, username, displayName, avatarUrl)
    }
}

public struct RoomPerson: Sendable, Hashable, Codable, Identifiable {
    public var id: String
    public var username: String
    public var displayName: String?
    public var avatarUrl: String?
    public var isVerified: Bool
    public var membershipBadge: String?
    public var creatorBadge: String?
    public var badges: [String]?
    /// "business", or nothing for a person.
    public var accountType: String?
    public var affiliation: RoomAffiliation?

    enum CodingKeys: String, CodingKey {
        case id, username, badges, affiliation
        case displayName = "display_name"
        case avatarUrl = "avatar_url"
        case isVerified = "is_verified"
        case membershipBadge = "membership_badge"
        case creatorBadge = "creator_badge"
        case accountType = "account_type"
    }

    public init(id: String, username: String, displayName: String? = nil, avatarUrl: String? = nil, isVerified: Bool = false,
                membershipBadge: String? = nil, creatorBadge: String? = nil, badges: [String]? = nil,
                accountType: String? = nil, affiliation: RoomAffiliation? = nil) {
        self.id = id
        self.username = username
        self.displayName = displayName
        self.avatarUrl = avatarUrl
        self.isVerified = isVerified
        self.membershipBadge = membershipBadge
        self.creatorBadge = creatorBadge
        self.badges = badges
        self.accountType = accountType
        self.affiliation = affiliation
    }
}

public struct RoomSeatProfile: Sendable, Hashable, Codable {
    public var seat: String
    public var profile: RoomPerson
}

public struct RoomOptions: Sendable, Hashable, Codable {
    /// Keep my rights and hide my profile in this room.
    public var anonymous: Bool?
    /// See `RoomNickname`. Only without a profile.
    public var guestName: String?
    public var allowGuests: Bool?
    public var allowedCountries: [String]?
    public var name: String?
    public var capacity: Int?
    public var listed: Bool?
    public var requiresApproval: Bool?
    public var code: String?
    public var chat: Bool?
    public var voice: Bool?
    public var channels: RoomChannels?

    public init(anonymous: Bool? = nil, guestName: String? = nil, allowGuests: Bool? = nil, allowedCountries: [String]? = nil, name: String? = nil,
                capacity: Int? = nil, listed: Bool? = nil, requiresApproval: Bool? = nil, code: String? = nil,
                chat: Bool? = nil, voice: Bool? = nil, channels: RoomChannels? = nil) {
        self.anonymous = anonymous
        self.guestName = guestName
        self.allowGuests = allowGuests
        self.allowedCountries = allowedCountries
        self.name = name
        self.capacity = capacity
        self.listed = listed
        self.requiresApproval = requiresApproval
        self.code = code
        self.chat = chat
        self.voice = voice
        self.channels = channels
    }
}

public struct RoomJoinOptions: Sendable, Hashable, Codable {
    public var anonymous: Bool?
    /// See `RoomNickname`. Only without a profile.
    public var guestName: String?
    public var code: String?
    public var spectator: Bool?

    public init(anonymous: Bool? = nil, guestName: String? = nil, code: String? = nil, spectator: Bool? = nil) {
        self.anonymous = anonymous
        self.guestName = guestName
        self.code = code
        self.spectator = spectator
    }
}

/// A 45-second media grant. It never reaches the game page.
public struct RoomVoiceAccess: Sendable, Hashable, Codable {
    public var url: String
    public var token: String
    public var revision: Int
    public var publish: Bool
    public var audioBitrate: Int?
}

public enum RoomChatTarget: Sendable, Hashable {
    case room
    case group
    /// One seat.
    case direct(String)
}

public struct RoomChatMessage: Sendable, Hashable, Identifiable {
    public var id: String
    public var from: String
    public var text: String
    public var target: RoomChatTarget
    /// The message it answers.
    public var reply: String?

    public init(id: String, from: String, text: String, target: RoomChatTarget, reply: String? = nil) {
        self.id = id
        self.from = from
        self.text = text
        self.target = target
        self.reply = reply
    }
}

/// Somebody's one emoji on a message. Nil took it back.
public struct RoomChatReaction: Sendable, Hashable {
    public var message: String
    public var from: String
    public var emoji: String?
    public var target: RoomChatTarget

    public init(message: String, from: String, emoji: String?, target: RoomChatTarget) {
        self.message = message
        self.from = from
        self.emoji = emoji
        self.target = target
    }
}

public struct RoomDataChange: Sendable, Hashable, Codable {
    public var collection: String
    public var key: String
    public var revision: String?
}

/// A newer build is live. With `reloadAt` the game restarts for everyone at that time.
public struct ReleaseNotice: Sendable, Hashable, Codable {
    public var version: Int
    /// UTC milliseconds.
    public var reloadAt: Double?

    public init(version: Int, reloadAt: Double? = nil) {
        self.version = version
        self.reloadAt = reloadAt
    }
}
