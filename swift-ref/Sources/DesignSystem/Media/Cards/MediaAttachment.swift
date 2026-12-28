import Foundation

/// A film, a song or another item that the server attached to a post, with everything its
/// card shows. The API resolves it from the provider; nothing in it comes from a member.
struct MediaResource: Equatable, Sendable {
    enum Kind: Equatable, Sendable { case film, song, other }

    let kind: Kind
    let title: String
    let subtitle: String?
    let image: String?
    let backdrop: String?
    let overview: String?
    /// Share of people who liked a film, 0 to 100.
    let score: Int?
    let minutes: Int?
    let year: Int?
    let link: URL?

    init?(type: String?, media: AnyCodable?) {
        guard let object = media?.value.object, let title = object["title"]?.string, !title.isEmpty else { return nil }
        let meta = object["meta"]?.object ?? [:]
        switch type ?? object["type"]?.string {
        case "movie": kind = .film
        case "song", "music": kind = .song
        default: kind = .other
        }
        self.title = title
        subtitle = object["subtitle"]?.string
        image = object["image"]?.string
        backdrop = object["backdrop"]?.string
        overview = meta["overview"]?.string
        score = meta["rate"]?.double.flatMap { $0 > 0 ? Int(($0 * 10).rounded()) : nil }
        minutes = meta["runtime"]?.int.flatMap { $0 > 0 ? $0 : nil }
        year = meta["year"]?.int
        link = (meta["url"]?.string ?? meta["previewUrl"]?.string).flatMap(URL.init(string:)).flatMap { $0.scheme == "https" ? $0 : nil }
    }
}

private extension AnyCodableValue {
    var double: Double? {
        switch self {
        case .int(let value): Double(value)
        case .double(let value): value
        default: nil
        }
    }
}

/// How the media of a post is shown.
enum MediaAttachment: Equatable, Sendable {
    case resource(MediaResource)
    case picture(String)
    case video(URL)
    case link(LinkTarget)
    /// A film or song that the provider no longer has.
    case unavailable

    /// Nil when there is nothing to show.
    init?(address: String?, type: String?, media: AnyCodable?) {
        let type = type?.lowercased() ?? ""
        let url = MediaURL.resolve(address)
        if let resource = MediaResource(type: type.isEmpty ? nil : type, media: media) {
            self = .resource(resource)
        } else if ["movie", "song", "music"].contains(type) {
            self = .unavailable
        } else if let url, type.hasPrefix("video") {
            self = .video(url)
        } else if let url, let target = LinkTarget(url), type == "link" || target.youTubeID != nil {
            self = .link(target)
        } else if let address, url != nil {
            // Uploads have been called "image/webp", "draw" and nothing at all over the years.
            self = .picture(address)
        } else {
            return nil
        }
    }
}

/// An address that a post links to.
struct LinkTarget: Hashable, Sendable {
    let url: URL
    /// The site without "www.".
    let site: String
    /// The part after the site, without the scheme or tracking values.
    let path: String
    let youTubeID: String?

    init?(_ url: URL) {
        guard ["https", "http"].contains(url.scheme?.lowercased()), let host = url.host?.lowercased(), !host.isEmpty else { return nil }
        self.url = url
        site = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        path = url.path == "/" ? "" : url.path
        youTubeID = Self.youTubeID(of: url, site: site)
    }

    private static func youTubeID(of url: URL, site: String) -> String? {
        let parts = url.path.split(separator: "/").map(String.init)
        let id: String?
        switch site {
        case "youtu.be":
            id = parts.first
        case "youtube.com", "m.youtube.com", "music.youtube.com", "youtube-nocookie.com":
            if parts.first == "watch" {
                id = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "v" }?.value
            } else {
                id = parts.count == 2 && ["shorts", "embed", "live"].contains(parts[0]) ? parts[1] : nil
            }
        default:
            id = nil
        }
        return id.flatMap { $0.range(of: "^[A-Za-z0-9_-]{11}$", options: .regularExpression) == nil ? nil : $0 }
    }
}
