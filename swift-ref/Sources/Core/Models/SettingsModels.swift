import Foundation

/// `GET settings` — the raw account + preferences payload (`types.ts`).
/// The untyped sections decode as `AnyCodable`; `Preferences` is extracted on
/// demand by the Settings layer.
struct SettingsInfo: Decodable, Sendable {
    struct User: Decodable, Sendable {
        let id: String
        let username: String?
        let email: String?
        let phone: String?
        let displayName: String?
        let givenName: String?
        let gender: String?
        let avatarUrl: String?
        let bio: String?
        let country: String?
        let preferredCategories: [String]?
        let isVerified: Bool
        let createdAt: String?
        enum CodingKeys: String, CodingKey {
            case id, username, email, phone, displayName, givenName, gender, avatarUrl
            case bio, country, preferredCategories, isVerified, createdAt
        }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decodeFlexibleID(forKey: .id)
            username = try c.decodeIfPresent(String.self, forKey: .username)
            email = try c.decodeIfPresent(String.self, forKey: .email)
            phone = try c.decodeIfPresent(String.self, forKey: .phone)
            displayName = try c.decodeIfPresent(String.self, forKey: .displayName)
            givenName = try c.decodeIfPresent(String.self, forKey: .givenName)
            gender = try c.decodeIfPresent(String.self, forKey: .gender)
            avatarUrl = try c.decodeIfPresent(String.self, forKey: .avatarUrl)
            bio = try c.decodeIfPresent(String.self, forKey: .bio)
            country = try c.decodeIfPresent(String.self, forKey: .country)
            preferredCategories = try c.decodeIfPresent([String].self, forKey: .preferredCategories)
            isVerified = try c.decodeIfPresent(Bool.self, forKey: .isVerified) ?? false
            createdAt = try c.decodeIfPresent(String.self, forKey: .createdAt)
        }
    }
    struct RawPreferences: Decodable, Sendable {
        let language: String?
        let theme: AnyCodable?
        let safety: AnyCodable?
        let inbox: AnyCodable?
        let notifications: AnyCodable?
        let privacyStatus: String?
        let og: OgPrefs?
    }
    struct Link: Decodable, Sendable {
        let id: String
        let type: String
        let url: String
        let title: String?
        let position: Int
        enum CodingKeys: String, CodingKey { case id, type, url, title, position }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decodeFlexibleID(forKey: .id)
            type = try c.decodeIfPresent(String.self, forKey: .type) ?? ""
            url = try c.decodeIfPresent(String.self, forKey: .url) ?? ""
            title = try c.decodeIfPresent(String.self, forKey: .title)
            position = try c.decodeIfPresent(Int.self, forKey: .position) ?? 0
        }
    }
    let user: User
    let plusActive: Bool?
    let preferences: RawPreferences?
    let links: [Link]
}

/// onvo Plus custom link-card (OG) preferences.
struct OgPrefs: Codable, Sendable, Equatable {
    let accent: String?
    let tagline: String?
}

/// `GET messages/:id/sender-location` (onvo Plus).
struct SenderLocation: Decodable, Sendable, Equatable {
    let country: String?
    let city: String?
    let lat: Double?
    let lng: Double?
    let precise: Bool
    enum CodingKeys: String, CodingKey { case country, city, lat, lng, precise }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        country = try c.decodeIfPresent(String.self, forKey: .country)
        city = try c.decodeIfPresent(String.self, forKey: .city)
        lat = try c.decodeIfPresent(Double.self, forKey: .lat)
        lng = try c.decodeIfPresent(Double.self, forKey: .lng)
        precise = try c.decodeIfPresent(Bool.self, forKey: .precise) ?? false
    }
}

/// `GET devices` — an active session/device row.
struct DeviceRow: Decodable, Sendable, Identifiable {
    let id: String
    let sessionId: String?
    let isCurrent: Bool
    let platform: String?
    let osVersion: String?
    let deviceModel: String?
    let deviceManufacturer: String?
    let appVersion: String?
    let ipAddress: String?
    let lastSeenAt: String?
    let createdAt: String?
    enum CodingKeys: String, CodingKey {
        case id, sessionId, isCurrent, platform, osVersion, deviceModel, deviceManufacturer
        case appVersion, ipAddress, lastSeenAt, createdAt
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeFlexibleID(forKey: .id)
        isCurrent = try c.decodeIfPresent(Bool.self, forKey: .isCurrent) ?? false
        sessionId = try c.decodeFlexibleIDIfPresent(forKey: .sessionId)
        platform = try c.decodeIfPresent(String.self, forKey: .platform)
        osVersion = try c.decodeIfPresent(String.self, forKey: .osVersion)
        deviceModel = try c.decodeIfPresent(String.self, forKey: .deviceModel)
        deviceManufacturer = try c.decodeIfPresent(String.self, forKey: .deviceManufacturer)
        appVersion = try c.decodeIfPresent(String.self, forKey: .appVersion)
        ipAddress = try c.decodeIfPresent(String.self, forKey: .ipAddress)
        lastSeenAt = try c.decodeIfPresent(String.self, forKey: .lastSeenAt)
        createdAt = try c.decodeIfPresent(String.self, forKey: .createdAt)
    }
}

/// `GET settings/blocked` — a mute/block row. The server resolves the display
/// label + handle (it never sends the raw vuse token), so the client just renders.
struct BlockedRow: Decodable, Sendable, Identifiable {
    let id: String
    let targetUserId: String?
    /// True for an anonymous-sender (vuse) block — drives the guest glyph.
    let isGuest: Bool
    /// "ONVO Guest", a real display name, or "Deleted account" — never a raw id.
    let targetLabel: String
    /// `@username` for real users, `#a1b2c3` for guests; nil if unavailable.
    let targetHandle: String?
    let targetAvatarUrl: String?
    let createdAt: String?
    enum CodingKeys: String, CodingKey {
        case id, targetUserId, isGuest, targetLabel, targetHandle, targetAvatarUrl, createdAt
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeFlexibleID(forKey: .id)
        targetUserId = try c.decodeFlexibleIDIfPresent(forKey: .targetUserId)
        isGuest = try c.decodeIfPresent(Bool.self, forKey: .isGuest) ?? (targetUserId == nil)
        targetLabel = try c.decodeIfPresent(String.self, forKey: .targetLabel) ?? "ONVO Guest"
        targetHandle = try c.decodeIfPresent(String.self, forKey: .targetHandle)
        targetAvatarUrl = try c.decodeIfPresent(String.self, forKey: .targetAvatarUrl)
        createdAt = try c.decodeIfPresent(String.self, forKey: .createdAt)
    }
}

/// `GET subscriptions/me`.
struct PlusStatus: Decodable, Sendable, Equatable {
    let plusActive: Bool
    let appleAvailable: Bool
    let plan: String?
    let state: String?
    /// Which provider owns the active subscription ("apple" / "stripe") — drives
    /// where "Manage" routes (Apple's sheet vs the Stripe billing portal).
    let provider: String?
    let currentPeriodEnd: String?
    enum CodingKeys: String, CodingKey { case plusActive, appleAvailable, plan, state, provider, currentPeriodEnd }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        plusActive = try c.decodeIfPresent(Bool.self, forKey: .plusActive) ?? false
        appleAvailable = try c.decodeIfPresent(Bool.self, forKey: .appleAvailable) ?? false
        plan = try c.decodeIfPresent(String.self, forKey: .plan)
        state = try c.decodeIfPresent(String.self, forKey: .state)
        provider = try c.decodeIfPresent(String.self, forKey: .provider)
        currentPeriodEnd = try c.decodeIfPresent(String.self, forKey: .currentPeriodEnd)
    }
}

struct DailySchedule: Decodable, Sendable, Identifiable {
    enum Kind: String, Sendable { case quiet = "quiet_hours", archive = "auto_archive" }

    let id: String
    let type: String
    let startsAt: String?
    let endsAt: String?

    var start: String { String((startsAt ?? "").prefix(5)) }
    var end: String { String((endsAt ?? "").prefix(5)) }
}
