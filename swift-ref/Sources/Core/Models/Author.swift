import Foundation

/// The business that somebody belongs to. Its small logo stands after the badges of their name.
struct Affiliation: Codable, Sendable, Hashable, Identifiable {
    let id: String
    let username: String
    let displayName: String?
    let avatarUrl: String?

    var name: String {
        let name = displayName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.isEmpty ? username : name
    }

    var author: Author { Author(id: id, username: username, displayName: displayName, avatarUrl: avatarUrl, isBusiness: true) }
}

/// What stands beside a name, for answers that spread a person over their own fields. The API calls it `publicMarks`.
struct AccountMarks: Decodable, Sendable, Hashable {
    var membershipBadge: String?
    var creatorBadge: String?
    var badges: [String] = []
    var isBusiness = false
    var affiliation: Affiliation?

    private enum CodingKeys: String, CodingKey { case membershipBadge, creatorBadge, badges, accountType, affiliation }

    init() {}

    init(_ author: Author) {
        (membershipBadge, creatorBadge, badges) = (author.membershipBadge, author.creatorBadge, author.badges)
        (isBusiness, affiliation) = (author.isBusiness, author.affiliation)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        membershipBadge = c.readText(.membershipBadge)
        creatorBadge = c.readText(.creatorBadge)
        badges = c.readList(.badges)
        isBusiness = c.readText(.accountType) == "business"
        affiliation = c.read(.affiliation)
    }
}

/// A person as every list, post, comment and message shows them.
struct Author: Codable, Sendable, Identifiable, Hashable {
    let id: String
    let username: String
    let displayName: String?
    let avatarUrl: String?
    /// The larger companion of `avatarUrl`. Missing in older cached responses.
    let avatarUrlLarge: String?
    let isVerified: Bool
    let bio: String?
    /// Only on a profile, when the person shows their country.
    let country: String?
    /// What stands beside the name. Raw texts: the badge views decide what they can draw.
    /// "plus" or "creator".
    let membershipBadge: String?
    /// The artwork a creator picked.
    let creatorBadge: String?
    /// Badges ONVO awarded.
    let badges: [String]
    /// A studio, a brand or ONVO itself, and not a person: the picture is square and the check is gold.
    let isBusiness: Bool
    let affiliation: Affiliation?
    /// Only lists that know the viewer say how the two are related.
    var isFollowing: Bool?
    var followRequested: Bool?
    var isPrivate: Bool?

    init(id: String, username: String, displayName: String? = nil,
         avatarUrl: String? = nil, avatarUrlLarge: String? = nil,
         isVerified: Bool = false, bio: String? = nil, country: String? = nil,
         membershipBadge: String? = nil, creatorBadge: String? = nil, badges: [String] = [],
         isBusiness: Bool = false, affiliation: Affiliation? = nil) {
        self.id = id
        self.username = username
        self.displayName = displayName
        self.avatarUrl = avatarUrl
        self.avatarUrlLarge = avatarUrlLarge
        self.isVerified = isVerified
        self.bio = bio
        self.country = country
        self.membershipBadge = membershipBadge
        self.creatorBadge = creatorBadge
        self.badges = badges
        self.isBusiness = isBusiness
        self.affiliation = affiliation
    }

    init(id: String, username: String, displayName: String?, avatarUrl: String?, avatarUrlLarge: String? = nil, marks: AccountMarks) {
        self.init(id: id, username: username, displayName: displayName, avatarUrl: avatarUrl, avatarUrlLarge: avatarUrlLarge,
                  membershipBadge: marks.membershipBadge, creatorBadge: marks.creatorBadge, badges: marks.badges,
                  isBusiness: marks.isBusiness, affiliation: marks.affiliation)
    }

    private enum CodingKeys: String, CodingKey {
        case id, username, displayName, avatarUrl, avatarUrlLarge, isVerified, bio, country
        case membershipBadge, creatorBadge, badges, accountType, affiliation, isFollowing, followRequested, isPrivate
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeFlexibleID(forKey: .id)
        username = c.read(.username, or: "")
        displayName = c.read(.displayName)
        avatarUrl = c.read(.avatarUrl)
        avatarUrlLarge = c.read(.avatarUrlLarge)
        isVerified = c.read(.isVerified, or: false)
        bio = c.read(.bio)
        country = c.read(.country)
        isFollowing = c.read(.isFollowing)
        followRequested = c.read(.followRequested)
        isPrivate = c.read(.isPrivate)
        membershipBadge = c.readText(.membershipBadge)
        creatorBadge = c.readText(.creatorBadge)
        badges = c.readList(.badges)
        isBusiness = c.readText(.accountType) == "business"
        affiliation = c.read(.affiliation)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(username, forKey: .username)
        try c.encodeIfPresent(displayName, forKey: .displayName)
        try c.encodeIfPresent(avatarUrl, forKey: .avatarUrl)
        try c.encodeIfPresent(avatarUrlLarge, forKey: .avatarUrlLarge)
        try c.encode(isVerified, forKey: .isVerified)
        try c.encodeIfPresent(bio, forKey: .bio)
        try c.encodeIfPresent(country, forKey: .country)
        try c.encodeIfPresent(isFollowing, forKey: .isFollowing)
        try c.encodeIfPresent(followRequested, forKey: .followRequested)
        try c.encodeIfPresent(isPrivate, forKey: .isPrivate)
        try c.encodeIfPresent(membershipBadge, forKey: .membershipBadge)
        try c.encodeIfPresent(creatorBadge, forKey: .creatorBadge)
        if !badges.isEmpty { try c.encode(badges, forKey: .badges) }
        if isBusiness { try c.encode("business", forKey: .accountType) }
        try c.encodeIfPresent(affiliation, forKey: .affiliation)
    }

    /// The label to show. Some people store "-" or "." because they want no name.
    var name: String {
        let name = displayName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.contains { $0.isLetter || $0.isNumber } ? name : username
    }

    var follow: FollowState {
        FollowState(following: isFollowing ?? false, requested: followRequested ?? false)
    }

    /// The server puts a guest in place of an anonymous person. No profile is behind it.
    var isGuest: Bool { id.isEmpty || id == "guest" }

    /// The anonymous sender shown as "ONVO Guest" (never "Anonymous").
    static let guest = Author(id: "guest", username: "anon", displayName: OnvoConfig.Brand.guestName)
}

/// How the viewer stands to an account.
enum FollowState: Sendable, Hashable {
    case none, requested, following

    init(following: Bool, requested: Bool) {
        self = following ? .following : requested ? .requested : .none
    }
}
