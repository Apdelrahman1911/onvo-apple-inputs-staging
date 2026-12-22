import Foundation

/// Social link kinds (`models.ts` LinkType). Each maps to a label + URL prefix.
enum LinkType: String, Codable, Sendable, CaseIterable {
    case ig, tw, tk, yt, sp, gh, ln, fb, sc, pt, sn, rd, wa, bh, an, gm

    var label: String {
        switch self {
        case .ig: "Instagram"; case .tw: "X"; case .tk: "TikTok"; case .yt: "YouTube"
        case .sp: "Spotify"; case .gh: "GitHub"; case .ln: "LinkedIn"; case .fb: "Facebook"
        case .sc: "SoundCloud"; case .pt: "Pinterest"; case .sn: "Snapchat"; case .rd: "Reddit"
        case .wa: "WhatsApp"; case .bh: "Behance"; case .an: "Anghami"; case .gm: "Email"
        }
    }
    var prefix: String {
        switch self {
        case .ig: "https://instagram.com/"; case .tw: "https://x.com/"
        case .tk: "https://tiktok.com/@"; case .yt: "https://youtube.com/@"
        case .sp: "https://open.spotify.com/user/"; case .gh: "https://github.com/"
        case .ln: "https://linkedin.com/in/"; case .fb: "https://facebook.com/"
        case .sc: "https://soundcloud.com/"; case .pt: "https://pinterest.com/"
        case .sn: "https://snapchat.com/add/"; case .rd: "https://reddit.com/user/"
        case .wa: "https://wa.me/"; case .bh: "https://behance.net/"
        case .an: "https://anghami.com/"; case .gm: "mailto:"
        }
    }
    var symbol: String {
        switch self {
        case .gm: "envelope"
        case .wa: "message"
        default: "link"
        }
    }
}

struct ProfileLink: Identifiable, Sendable, Equatable {
    let id: String
    let type: LinkType
    let url: String

    /// Best-effort tappable URL. People routinely save links without a scheme
    /// ("x.com/foo") or as a bare handle, and `URL(string:)` then produces a
    /// scheme-less relative URL that silently fails to open. Prepend `https://`
    /// (or `mailto:` for email) when no scheme is present so the link works.
    var resolvedURL: URL? {
        let raw = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return nil }
        if raw.contains("://") || raw.hasPrefix("mailto:") { return URL(string: raw) }
        if type == .gm { return URL(string: "mailto:" + raw) }
        return URL(string: "https://" + raw)
    }
}

/// Full profile (`models.ts` Profile = Author + extras). Decoded from the
/// `GET users/:id` wire shape (counts.posts → threads, viewer flags flattened).
/// `isSelf` is set by the caller against the current user.
struct Profile: Identifiable, Sendable, Equatable {
    let id: String
    let username: String
    let displayName: String?
    let avatarUrl: String?
    /// 400×400 companion from the API — always populated alongside
    /// `avatarUrl`. Optional to stay compatible with stale cached
    /// responses that predate the field.
    let avatarUrlLarge: String?
    let isVerified: Bool
    let bio: String?
    let givenName: String?
    let country: String?
    let gender: String?
    let tagline: String?
    let plusActive: Bool
    var counts: Counts
    var links: [ProfileLink]
    var isPrivate: Bool = false
    var followRequested: Bool = false
    var isFollowing: Bool
    var isMuted: Bool
    var isSelf: Bool

    struct Counts: Sendable, Equatable {
        var followers: Int
        var following: Int
        var threads: Int
    }

    var isLocked: Bool { isPrivate && !isSelf && !isFollowing }

    mutating func applyFollow(following: Bool, requested: Bool) {
        if following != isFollowing {
            counts.followers = max(0, counts.followers + (following ? 1 : -1))
        }
        isFollowing = following
        followRequested = requested && !following
        if followRequested { isPrivate = true }
    }

    var author: Author {
        Author(id: id, username: username, displayName: displayName,
               avatarUrl: avatarUrl, avatarUrlLarge: avatarUrlLarge,
               isVerified: isVerified, bio: bio)
    }
}

extension Profile: Decodable {
    private enum CodingKeys: String, CodingKey {
        case id, username, displayName, avatarUrl, avatarUrlLarge, isVerified, bio
        case givenName, country, gender, tagline, plusActive, counts, viewer, links, isPrivate
    }
    private struct WireCounts: Decodable { let followers: Int?; let following: Int?; let posts: Int?; let threads: Int? }
    private struct WireViewer: Decodable { let isFollowing: Bool?; let isMuted: Bool?; let followRequested: Bool? }
    private struct WireLink: Decodable {
        let id: String; let type: String; let url: String
        enum CodingKeys: String, CodingKey { case id, type, url }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decodeFlexibleID(forKey: .id)
            type = try c.decodeIfPresent(String.self, forKey: .type) ?? ""
            url = try c.decodeIfPresent(String.self, forKey: .url) ?? ""
        }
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
        givenName = try c.decodeIfPresent(String.self, forKey: .givenName)
        country = try c.decodeIfPresent(String.self, forKey: .country)
        gender = try c.decodeIfPresent(String.self, forKey: .gender)
        tagline = try c.decodeIfPresent(String.self, forKey: .tagline)
        plusActive = try c.decodeIfPresent(Bool.self, forKey: .plusActive) ?? false

        let wc = try c.decodeIfPresent(WireCounts.self, forKey: .counts)
        counts = Counts(followers: wc?.followers ?? 0,
                        following: wc?.following ?? 0,
                        threads: wc?.threads ?? wc?.posts ?? 0)

        let wv = try c.decodeIfPresent(WireViewer.self, forKey: .viewer)
        isPrivate = try c.decodeIfPresent(Bool.self, forKey: .isPrivate) ?? false
        followRequested = wv?.followRequested ?? false
        isFollowing = wv?.isFollowing ?? false
        isMuted = wv?.isMuted ?? false
        isSelf = false

        let wl = try c.decodeIfPresent([WireLink].self, forKey: .links) ?? []
        links = wl.compactMap { raw in
            guard let t = LinkType(rawValue: raw.type) else { return nil }
            return ProfileLink(id: raw.id, type: t, url: raw.url)
        }
    }
}

/// Account view of the signed-in user (built from SettingsInfo).
struct Account: Sendable, Equatable {
    var username: String
    var email: String
    var phone: String?
    var gender: String
    var country: String
    var oauth: OAuth
    struct OAuth: Sendable, Equatable { var google: Bool; var apple: Bool; var twitter: Bool }
}
