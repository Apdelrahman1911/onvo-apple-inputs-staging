import Foundation
import OnvoPlay

/// The person or team behind a game.
struct GameCreator: Decodable, Sendable, Hashable, Identifiable {
    let id: String
    let displayName: String?
    let avatarUrl: String?
    let isVerified: Bool
    /// "plus" or "creator". Nil without an active plan.
    let membershipBadge: String?
    /// Artwork a Creator member chose: creator, arcade, crown, play or plus.
    let creatorBadge: String?
    /// Awards given by ONVO: onvo, arcade, crown, play.
    let badges: [String]
    let isBusiness: Bool
    let affiliation: Affiliation?

    private enum CodingKeys: String, CodingKey {
        case id, displayName, avatarUrl, isVerified, membershipBadge, creatorBadge, badges, accountType, affiliation
    }

    init(id: String, displayName: String? = nil, avatarUrl: String? = nil, isVerified: Bool = false,
         membershipBadge: String? = nil, creatorBadge: String? = nil, badges: [String] = [],
         isBusiness: Bool = false, affiliation: Affiliation? = nil) {
        self.id = id
        self.displayName = displayName
        self.avatarUrl = avatarUrl
        self.isVerified = isVerified
        self.membershipBadge = membershipBadge
        self.creatorBadge = creatorBadge
        self.badges = badges
        self.isBusiness = isBusiness
        self.affiliation = affiliation
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeFlexibleID(forKey: .id)
        displayName = c.readText(.displayName)
        avatarUrl = c.readText(.avatarUrl)
        isVerified = c.read(.isVerified, or: false)
        membershipBadge = c.readText(.membershipBadge)
        creatorBadge = c.readText(.creatorBadge)
        badges = c.readList(.badges)
        isBusiness = c.readText(.accountType) == "business"
        affiliation = c.read(.affiliation)
    }
}

/// One published release: a Store card, a game page, or the page behind a private link.
/// Everything in the manifest reads like a property of the game: `game.title`, `game.images`.
@dynamicMemberLookup
struct Game: Decodable, Sendable, Hashable, Identifiable {
    /// The Store ID, or `link_` and 40 hex digits. `game` in the API.
    let id: String
    /// Grows with every release. Rooms and invitations belong to one of them.
    let version: Int
    /// The digest of the bundle, checked before every run.
    let sha256: String
    let manifest: GameManifest
    let createdAt: Date?
    /// Set again by every release. Nil behind a private link.
    let publishedAt: Date?
    /// The published files. Missing on older releases.
    let pageUrl: URL?

    /// The username of the creator.
    let creator: String
    let creatorProfile: GameCreator
    /// The creator shows it first on their profile, with a few words of theirs.
    var pinned: Bool
    var pinNote: String?
    /// Only the server knows it, and only for a member.
    var saved: Bool?

    /// Nil behind a private link.
    var plays: Int?
    var ratingAverage: Double?
    var ratingCount: Int
    /// Votes for 5, 4, 3, 2 and 1 stars, in that order.
    var ratingDistribution: [Int]?
    /// Counts nested replies and ones this viewer can not see.
    var replyCount: Int

    /// Nil means that the room service did not answer, not zero.
    let publicRooms: Int?
    let playersOnline: Int?

    private enum CodingKeys: String, CodingKey {
        case id = "game"
        case version, sha256, createdAt, publishedAt, pageUrl, creator, creatorProfile, pinned, pinNote, saved, plays
        case ratingAverage, ratingCount, ratingDistribution, replyCount, publicRooms, playersOnline
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        version = try c.decode(Int.self, forKey: .version)
        sha256 = try c.decode(String.self, forKey: .sha256)
        manifest = try GameManifest(from: decoder)
        createdAt = c.readDate(.createdAt)
        publishedAt = c.readDate(.publishedAt)
        pageUrl = c.read(.pageUrl)
        creator = try c.decode(String.self, forKey: .creator)
        creatorProfile = try c.decode(GameCreator.self, forKey: .creatorProfile)
        pinned = c.read(.pinned, or: false)
        pinNote = c.readText(.pinNote)
        saved = c.read(.saved)
        plays = c.read(.plays)
        ratingAverage = c.read(.ratingAverage)
        ratingCount = c.read(.ratingCount, or: 0)
        ratingDistribution = c.read(.ratingDistribution)
        replyCount = c.read(.replyCount, or: 0)
        publicRooms = c.read(.publicRooms)
        playersOnline = c.read(.playersOnline)
    }

    /// A private build of the creator, so that the preview uses the same screens as the Store.
    /// The page of a game that is not in the Store, with the listing as it is saved.
    init(preview project: Project, creator: String, creatorProfile: GameCreator) {
        id = project.id
        version = project.latest
        sha256 = ""
        manifest = project.listing
        createdAt = nil
        publishedAt = nil
        pageUrl = nil
        self.creator = creator
        self.creatorProfile = creatorProfile
        pinned = false
        ratingCount = 0
        replyCount = 0
        publicRooms = nil
        playersOnline = nil
    }

    init(preview build: GameBuild, creator: String, creatorProfile: GameCreator) {
        id = build.game
        version = build.version
        sha256 = build.sha256
        manifest = build.manifest
        createdAt = build.createdAt
        publishedAt = nil
        pageUrl = nil
        self.creator = creator
        self.creatorProfile = creatorProfile
        pinned = false
        ratingCount = 0
        replyCount = 0
        publicRooms = nil
        playersOnline = nil
    }

    subscript<Value>(dynamicMember path: KeyPath<GameManifest, Value>) -> Value { manifest[keyPath: path] }

    var isLink: Bool { GameID.isLink(id) }

    /// A signed-out visitor can play. A Store game lets guests in through its rooms only.
    var allowsGuests: Bool { manifest.guests && (isLink || manifest.online) }

    /// Shows a vote before the server answers. Rounded like the server does it, so that the
    /// next refresh does not make the number jump.
    mutating func replaceVote(_ old: Int?, with new: Int?) {
        guard var votes = ratingDistribution, votes.count == 5 else { return }
        if let old, GameLimits.stars.contains(old), votes[5 - old] > 0 { votes[5 - old] -= 1 }
        if let new, GameLimits.stars.contains(new) { votes[5 - new] += 1 }
        let count = votes.reduce(0, +)
        let sum = votes.enumerated().reduce(0) { $0 + $1.element * (5 - $1.offset) }
        ratingDistribution = votes
        ratingCount = count
        ratingAverage = count == 0 ? nil : Double((20 * sum + count) / (2 * count)) / 10
    }
}

/// The game itself. Newer servers describe an archive on the CDN, older ones send the whole
/// game as one text of up to 12 MB.
struct GamePackage: Decodable, Sendable {
    enum Delivery: Sendable {
        case archive(GameArchive)
        case bundle(String)
    }

    let build: GameBuild
    let delivery: Delivery

    private enum CodingKeys: String, CodingKey { case archive, bundle }

    init(from decoder: Decoder) throws {
        build = try GameBuild(from: decoder)
        let values = try decoder.container(keyedBy: CodingKeys.self)
        if let archive = try values.decodeIfPresent(GameArchive.self, forKey: .archive) {
            delivery = .archive(archive)
        } else {
            delivery = .bundle(try values.decode(String.self, forKey: .bundle))
        }
    }
}

/// A game on the profile of its creator, and what they say about it.
struct GamePin: Codable, Equatable, Sendable {
    static let limit = 3, noteLimit = 40

    let game: String
    var note: String?
}
