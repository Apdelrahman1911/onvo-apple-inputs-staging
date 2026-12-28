import Foundation

/// How the page of an account is drawn.
enum ProfileSkin: String, Codable, Sendable, CaseIterable { case classic, gamer }

/// One way the public page can look: a picture of this very page, drawn by the server.
/// One that this build does not know is skipped.
struct ProfileLook: Decodable, Sendable, Equatable, Identifiable {
    struct Words: Decodable, Sendable, Equatable {
        let en: String
        let ar: String

        func shown(in language: AppLocale = .current) -> String { language == .ar ? ar : en }
    }

    struct Picture: Decodable, Sendable, Equatable {
        let url: String
        let width: Double
        let height: Double

        var ratio: Double { width > 0 && height > 0 ? width / height : 0.8 }
    }

    let skin: ProfileSkin
    let name: Words
    let about: Words
    let image: Picture

    var id: ProfileSkin { skin }
}

/// What stands at the top of a profile: nothing, the pinned game, or a picture.
enum ProfileHeader: String, Codable, Sendable, CaseIterable { case none, game, image }

/// `GET users/:id`.
struct Profile: Identifiable, Sendable, Equatable {
    enum Status: String, Codable, Sendable { case active, suspended, deactivated, deleted }

    /// The person as lists show them, with the relationship filled in.
    private(set) var author: Author
    let status: Status
    let givenName: String?
    let country: String?
    let gender: String?
    let tagline: String?
    let plusActive: Bool
    let skin: ProfileSkin
    /// With `.game` only the creator’s pinned game can supply the cover.
    let header: ProfileHeader
    let headerUrl: String?
    let smallAvatar: Bool
    /// A story the viewer can open.
    let storyId: String?
    let createdAt: String?
    var links: [ProfileLink]
    var counts: Counts
    var isPrivate: Bool
    private(set) var follow: FollowState
    /// The viewer blocked this account. The API calls it muted.
    var isMuted: Bool
    /// This account waits for the viewer to join its crew.
    var invitesToCrew = false
    /// Set by the screen. The server does not say it.
    var isSelf = false

    struct Counts: Sendable, Equatable {
        var followers = 0
        var following = 0
        /// Own posts and answers. Zero for accounts from before it was counted.
        var posts = 0
    }

    var id: String { author.id }
    var username: String { author.username }
    var displayName: String? { author.displayName }
    var avatarUrl: String? { author.avatarUrl }
    var avatarUrlLarge: String? { author.avatarUrlLarge }
    var isVerified: Bool { author.isVerified }
    var bio: String? { author.bio }
    var isFollowing: Bool { follow == .following }
    var followRequested: Bool { follow == .requested }

    /// What the viewer gets to see below the header.
    enum Access: Sendable, Equatable { case open, blocked, locked(requested: Bool) }

    var access: Access {
        if isSelf { return .open }
        if isMuted { return .blocked }
        return isLocked ? .locked(requested: followRequested) : .open
    }

    var isLocked: Bool { isPrivate && !isSelf && !isFollowing }

    /// Shows a tap at once, and the answer of the server after it.
    mutating func apply(_ next: FollowState) {
        if next == .following, follow != .following { counts.followers += 1 }
        if next != .following, follow == .following { counts.followers = max(0, counts.followers - 1) }
        follow = next
        author.isFollowing = next == .following
        author.followRequested = next == .requested
        // Only private accounts answer with a request.
        if next == .requested { isPrivate = true }
    }
}

extension Profile: Decodable {
    private enum CodingKeys: String, CodingKey {
        case status, givenName, country, gender, tagline, plusActive, profileSkin, profileHeader, headerUrl
        case smallAvatar, storyId, createdAt, links, counts, isPrivate, viewer
    }

    init(from decoder: Decoder) throws {
        author = try Author(from: decoder)
        let c = try decoder.container(keyedBy: CodingKeys.self)
        status = c.read(.status, or: .active)
        givenName = c.readText(.givenName)
        country = c.readText(.country)
        gender = c.readText(.gender).flatMap { ["male", "female"].contains($0) ? $0 : nil }
        tagline = c.readText(.tagline)
        plusActive = c.read(.plusActive, or: false)
        skin = c.read(.profileSkin, or: .classic)
        header = c.read(.profileHeader, or: .game)
        headerUrl = c.readText(.headerUrl)
        smallAvatar = c.read(.smallAvatar, or: false)
        storyId = c.readID(.storyId)
        createdAt = c.read(.createdAt)
        links = c.readList(.links)
        counts = c.read(.counts, or: Counts())
        isPrivate = c.read(.isPrivate, or: false)
        let viewer: Viewer? = c.read(.viewer)
        follow = FollowState(following: viewer?.isFollowing ?? false, requested: viewer?.followRequested ?? false)
        isMuted = viewer?.isMuted ?? false
        invitesToCrew = viewer?.crewInvited ?? false
        author.isFollowing = follow == .following
        author.followRequested = follow == .requested
    }

    private struct Viewer: Decodable {
        let isFollowing: Bool?
        let followRequested: Bool?
        let isMuted: Bool?
        let crewInvited: Bool?
    }
}

extension Profile.Counts: Decodable {
    private enum CodingKeys: String, CodingKey { case followers, following, posts }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        followers = c.read(.followers, or: 0)
        following = c.read(.following, or: 0)
        posts = c.read(.posts, or: 0)
    }
}

/// A link of a type this build does not know is skipped.
extension ProfileLink: Decodable {
    private enum CodingKeys: String, CodingKey { case id, type, url, title }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeFlexibleID(forKey: .id)
        type = try c.decode(LinkType.self, forKey: .type)
        url = try c.decode(String.self, forKey: .url)
        title = c.readText(.title)
    }
}
