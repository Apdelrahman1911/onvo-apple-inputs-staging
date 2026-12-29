import Foundation

/// `GET settings`.
struct SettingsInfo: Decodable, Sendable {
    var user: User
    let plusActive: Bool?
    /// Nil until the account saves its first preference.
    var preferences: RawPreferences?
    let links: [Link]
    /// Every look the public page can have. The server draws them.
    let looks: [ProfileLook]

    /// The ways to sign in besides the password.
    struct Providers: Sendable, Equatable {
        let google: Bool
        let apple: Bool
        let twitter: Bool
    }

    struct User: Sendable, Equatable {
        let id: String
        var username: String?
        var email: String?
        var emailVerified: Bool
        let oauth: Providers?
        var phone: String?
        var displayName: String?
        var givenName: String?
        /// "male", "female" or "other". Nil when it was never set.
        var gender: String?
        var birthDate: String?
        var showGender: Bool
        var profileSetupRequired: Bool
        /// Nil when the account has no photo of its own.
        var avatarUrl: String?
        var bio: String?
        var country: String?
        var preferredCategories: [String]?
        let isVerified: Bool
        var skin: ProfileSkin
        var header: ProfileHeader
        var headerUrl: String?
        var smallAvatar: Bool
        var showCountry: Bool
        /// Shows the public room this person is in on their profile.
        var showRoom: Bool
        let createdAt: String?
    }

    /// The sections as the server has them. `AccountPreferences` reads them.
    struct RawPreferences: Sendable {
        let language: String?
        let theme: AnyCodable?
        let safety: AnyCodable?
        let inbox: AnyCodable?
        let notifications: AnyCodable?
        let privacyStatus: String?
        let creatorBadge: String?
        let og: OgPrefs?
    }

    struct Link: Sendable, Equatable {
        let id: String
        let type: String
        let url: String
        let title: String?
        let position: Int
    }
}

/// How the link card of the account looks elsewhere, with ONVO Plus.
struct OgPrefs: Codable, Sendable, Equatable {
    /// "#rrggbb".
    let accent: String?
    let tagline: String?
}

/// A row of `GET settings/blocked`. The server fills the label and never sends the id of an
/// anonymous sender.
struct BlockedRow: Sendable, Identifiable, Equatable {
    let id: String
    let targetUserId: String?
    let isGuest: Bool
    let targetLabel: String
    /// "@username", or "#a1b2c3" for a guest.
    let targetHandle: String?
    let targetAvatarUrl: String?
    let createdAt: String?

    /// Deleting an account renames its handle. The label stays.
    var isDeleted: Bool {
        !isGuest && (targetLabel == "Deleted account" || targetHandle?.hasPrefix("@deleted_") == true)
    }
}

// MARK: - Decoding

extension SettingsInfo {
    private enum CodingKeys: String, CodingKey { case user, plusActive, preferences, links, profileLooks }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        user = try c.decode(User.self, forKey: .user)
        plusActive = c.read(.plusActive)
        // Saving on top of sections that were not read would erase them, so this must not pass.
        preferences = try c.decodeIfPresent(RawPreferences.self, forKey: .preferences)
        links = c.readList(.links)
        looks = c.readList(.profileLooks)
    }
}

extension SettingsInfo.User: Decodable {
    private enum CodingKeys: String, CodingKey {
        case id, username, email, emailVerified, oauth, phone, displayName, givenName, gender, avatarUrl
        case bio, country, preferredCategories, isVerified, profileSkin, profileHeader, headerUrl
        case smallAvatar, showCountry, showRoom, createdAt, birthDate, showGender, profileSetupRequired
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeFlexibleID(forKey: .id)
        username = c.readText(.username)
        email = c.readText(.email)
        emailVerified = c.read(.emailVerified, or: false)
        oauth = c.read(.oauth)
        phone = c.readText(.phone)
        displayName = c.readText(.displayName)
        givenName = c.readText(.givenName)
        // What old accounts have instead of nothing.
        gender = c.readText(.gender).flatMap { ["male", "female"].contains($0) ? $0 : nil }
        birthDate = c.readText(.birthDate)
        showGender = c.read(.showGender, or: true)
        profileSetupRequired = c.read(.profileSetupRequired, or: false)
        avatarUrl = c.readText(.avatarUrl)
        bio = c.readText(.bio)
        country = c.readText(.country)
        preferredCategories = c.read(.preferredCategories)
        isVerified = c.read(.isVerified, or: false)
        skin = c.read(.profileSkin, or: .classic)
        header = c.read(.profileHeader, or: .game)
        headerUrl = c.readText(.headerUrl)
        smallAvatar = c.read(.smallAvatar, or: false)
        showCountry = c.read(.showCountry, or: false)
        showRoom = c.read(.showRoom, or: false)
        createdAt = c.read(.createdAt)
    }
}

extension SettingsInfo.Providers: Decodable {
    private enum CodingKeys: String, CodingKey { case google, apple, twitter }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        google = c.read(.google, or: false)
        apple = c.read(.apple, or: false)
        twitter = c.read(.twitter, or: false)
    }
}

extension SettingsInfo.RawPreferences: Decodable {
    private enum CodingKeys: String, CodingKey {
        case language, theme, safety, inbox, notifications, privacyStatus, creatorBadge, og
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        language = c.readText(.language)
        theme = c.read(.theme)
        safety = c.read(.safety)
        inbox = c.read(.inbox)
        notifications = c.read(.notifications)
        privacyStatus = c.readText(.privacyStatus)
        creatorBadge = c.readText(.creatorBadge)
        og = c.read(.og)
    }
}

extension SettingsInfo.Link: Decodable {
    private enum CodingKeys: String, CodingKey { case id, type, url, title, position }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeFlexibleID(forKey: .id)
        type = c.read(.type, or: "")
        url = c.read(.url, or: "")
        title = c.readText(.title)
        position = c.read(.position, or: 0)
    }
}

extension BlockedRow: Decodable {
    private enum CodingKeys: String, CodingKey {
        case id, targetUserId, isGuest, targetLabel, targetHandle, targetAvatarUrl, createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeFlexibleID(forKey: .id)
        targetUserId = c.readID(.targetUserId)
        isGuest = c.read(.isGuest) ?? (targetUserId == nil)
        targetLabel = c.readText(.targetLabel) ?? OnvoConfig.Brand.guestName
        targetHandle = c.readText(.targetHandle)
        targetAvatarUrl = c.readText(.targetAvatarUrl)
        createdAt = c.read(.createdAt)
    }
}
