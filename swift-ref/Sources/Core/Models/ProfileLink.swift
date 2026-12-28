import Foundation

/// The services a profile can link to.
enum LinkType: String, Codable, Sendable, CaseIterable {
    case ig, tw, tk, yt, sp, gh, ln, fb, sc, pt, sn, rd, wa, bh, an, gm

    var label: String {
        switch self {
        case .ig: "Instagram"
        case .tw: "X"
        case .tk: "TikTok"
        case .yt: "YouTube"
        case .sp: "Spotify"
        case .gh: "GitHub"
        case .ln: "LinkedIn"
        case .fb: "Facebook"
        case .sc: "SoundCloud"
        case .pt: "Pinterest"
        case .sn: "Snapchat"
        case .rd: "Reddit"
        case .wa: "WhatsApp"
        case .bh: "Behance"
        case .an: "Anghami"
        case .gm: "Email"
        }
    }

    var prefix: String {
        switch self {
        case .ig: "https://instagram.com/"
        case .tw: "https://x.com/"
        case .tk: "https://tiktok.com/@"
        case .yt: "https://youtube.com/@"
        case .sp: "https://open.spotify.com/user/"
        case .gh: "https://github.com/"
        case .ln: "https://linkedin.com/in/"
        case .fb: "https://facebook.com/"
        case .sc: "https://soundcloud.com/"
        case .pt: "https://pinterest.com/"
        case .sn: "https://snapchat.com/add/"
        case .rd: "https://reddit.com/user/"
        case .wa: "https://wa.me/"
        case .bh: "https://behance.net/"
        case .an: "https://anghami.com/"
        case .gm: "mailto:"
        }
    }
}

struct ProfileLink: Identifiable, Sendable, Hashable {
    static let maxCount = 20

    let id: String
    let type: LinkType
    let url: String
    /// Links are saved as one list, so an editor must send this back or it is lost.
    var title: String?

    /// The address to open. The server stores any text, so only web pages and mail pass.
    var destination: URL? {
        let raw = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty, raw != type.prefix else { return nil }
        if let link = URL(string: raw), let scheme = link.scheme?.lowercased() {
            switch scheme {
            case "mailto": return link
            case "https", "http": return link.host?.isEmpty == false ? link : nil
            default: return nil
            }
        }
        if type == .gm { return raw.contains("@") ? URL(string: "mailto:" + raw) : nil }
        if raw.contains(".") { return URL(string: "https://" + raw) }
        return URL(string: type.prefix + raw.drop { $0 == "@" })
    }
}

/// One link as `POST settings/links` takes it. The list replaces all links.
struct ProfileLinkInput: Encodable, Sendable, Equatable {
    let type: String
    let url: String
    var title: String?
}
