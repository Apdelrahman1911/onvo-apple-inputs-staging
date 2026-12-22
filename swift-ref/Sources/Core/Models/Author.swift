import Foundation

/// Base author shape (`types.ts`). Lean authors on feed posts may omit `bio`.
/// All optional/nullable string fields decode from `null` or absence alike.
struct Author: Codable, Sendable, Identifiable, Equatable, Hashable {
    let id: String
    let username: String
    let displayName: String?
    let avatarUrl: String?
    /// 400×400 companion of `avatarUrl` — populated by the API alongside
    /// every avatar_url. Optional to defend against an older cached DTO
    /// that predates the field; `AvatarViewer` derives a fallback via
    /// URL-swap when it's missing.
    let avatarUrlLarge: String?
    let isVerified: Bool
    var isFollowing: Bool? = nil
    var followRequested: Bool? = nil
    let bio: String?

    init(id: String, username: String, displayName: String? = nil,
         avatarUrl: String? = nil, avatarUrlLarge: String? = nil,
         isVerified: Bool = false, bio: String? = nil) {
        self.id = id
        self.username = username
        self.displayName = displayName
        self.avatarUrl = avatarUrl
        self.avatarUrlLarge = avatarUrlLarge
        self.isVerified = isVerified
        self.bio = bio
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeFlexibleID(forKey: .id)
        username = try c.decodeIfPresent(String.self, forKey: .username) ?? ""
        displayName = try c.decodeIfPresent(String.self, forKey: .displayName)
        avatarUrl = try c.decodeIfPresent(String.self, forKey: .avatarUrl)
        avatarUrlLarge = try c.decodeIfPresent(String.self, forKey: .avatarUrlLarge)
        isVerified = try c.decodeIfPresent(Bool.self, forKey: .isVerified) ?? false
        bio = try c.decodeIfPresent(String.self, forKey: .bio)
        isFollowing = try c.decodeIfPresent(Bool.self, forKey: .isFollowing)
        followRequested = try c.decodeIfPresent(Bool.self, forKey: .followRequested)
    }

    /// Best display label, falling back to `@username`.
    var name: String {
        if let displayName, !displayName.isEmpty { return displayName }
        return username
    }

    /// The anonymous sender shown as "ONVO Guest" (never "Anonymous").
    static let guest = Author(
        id: "guest", username: "anon",
        displayName: OnvoConfig.Brand.guestName, avatarUrl: nil, isVerified: false
    )
}
