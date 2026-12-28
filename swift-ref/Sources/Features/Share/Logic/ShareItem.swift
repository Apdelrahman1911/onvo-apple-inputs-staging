import Foundation

/// Something that people take out of the app: as an address, and as a picture of its own.
///
///     .sheet(item: $sharing) { ShareSheet(item: $0) }
///     sharing = ShareItem.post(message, threadOwner: owner)
struct ShareItem: Identifiable, Equatable {
    /// A game is shared as itself, as an invitation to play it, or as a room that is open.
    enum Kind: CaseIterable { case post, profile, messageLink, question, game, invite, room, story }

    let kind: Kind
    /// Nil for a question, which is shared only as a picture.
    let url: URL?
    /// Whose name stands on the preview and on the picture. Never the sender of a question.
    let author: Author
    /// The post, the answer or the bio.
    var text: String?
    var question: String?
    /// The picture that belongs to it: the photo of a post, the cover of a game or of a profile.
    var art: String?
    /// The name of a game or a room.
    var title: String?

    var id: String { url?.absoluteString ?? "question/\(author.username)/\(question ?? "")" }

    /// Stories are pictures already, and everything else gets one.
    var hasPicture: Bool { kind != .story }

    /// A post, an answer or a comment. Nil when it has no address yet.
    /// - Parameter threadOwner: the author of the post, for a comment below it.
    static func post(_ message: Message, threadOwner: Author? = nil, base: URL = OnvoConfig.webBaseURL) -> ShareItem? {
        guard let url = PostLink.url(base: base, of: message, threadOwner: threadOwner) else { return nil }
        let media = message.attachment
        // Uploads have been called "image/webp", "draw" and nothing at all over the years, so the others are what is known.
        let type = message.mediaType?.lowercased() ?? ""
        let isPhoto = !["game", "movie", "song", "music", "link"].contains(type) && !type.hasPrefix("video")
        let photo = isPhoto ? message.mediaUrl : nil
        return ShareItem(kind: .post, url: url, author: message.author ?? .guest, text: message.body, question: message.question?.body,
                         art: photo ?? media?.backdrop ?? media?.image, title: photo == nil ? media?.title : nil)
    }

    /// - Parameter cover: the picture at the top of the profile.
    static func profile(_ person: Author, bio: String? = nil, cover: String? = nil, base: URL = OnvoConfig.webBaseURL) -> ShareItem {
        ShareItem(kind: .profile, url: MemberAddress.profile(person.username, base: base), author: person,
                  text: bio ?? person.bio, art: cover)
    }

    /// The own address that opens the box for anonymous messages.
    static func messageLink(_ owner: Author, base: URL = OnvoConfig.webBaseURL) -> ShareItem {
        ShareItem(kind: .messageLink, url: MemberAddress.message(owner.username, base: base), author: owner, text: owner.bio)
    }

    /// A received question as a picture. Takes only its text, so its sender can not end up on it.
    static func question(_ text: String, to owner: Author) -> ShareItem {
        ShareItem(kind: .question, url: nil, author: owner, question: text)
    }

    /// - Parameters:
    ///   - address: of the game, the invitation or the room, as `SharePlan` knows it.
    ///   - details: what stands below the name, such as the genre and the players.
    static func game(_ game: Game, plan: SharePlan, room: String?, details: String?, base: URL = OnvoConfig.webBaseURL) -> ShareItem {
        let kind: Kind = switch plan.kind {
        case .game: .game
        case .invite: .invite
        case .room: .room
        }
        let maker = game.creatorProfile
        let creator = Author(id: "", username: game.creator, displayName: maker.displayName, avatarUrl: maker.avatarUrl, isVerified: maker.isVerified,
                             membershipBadge: maker.membershipBadge, creatorBadge: maker.creatorBadge, badges: maker.badges, isBusiness: maker.isBusiness, affiliation: maker.affiliation)
        return ShareItem(kind: kind, url: plan.address(site: base), author: creator, text: details, art: game.cover,
                         title: room ?? game.title)
    }

    static func story(_ story: Story, base: URL = OnvoConfig.webBaseURL) -> ShareItem {
        ShareItem(kind: .story, url: story.link(), author: story.user)
    }
}

/// The public addresses of a member.
enum MemberAddress {
    static func profile(_ username: String, base: URL = OnvoConfig.webBaseURL) -> URL {
        base.appendingPathComponent(username)
    }

    static func message(_ username: String, base: URL = OnvoConfig.webBaseURL) -> URL {
        let page = profile(username, base: base)
        var parts = URLComponents(url: page, resolvingAgainstBaseURL: false)
        parts?.fragment = "message"
        return parts?.url ?? page
    }

    /// Without the scheme, as people write it: onvo.me/maya.
    static func text(_ url: URL) -> String {
        let address = url.absoluteString
        guard let scheme = address.range(of: "://") else { return address }
        return String(address[scheme.upperBound...])
    }
}

/// The apps and pages that take a link with a few words.
enum SharePlatform: String, CaseIterable, Identifiable {
    case whatsApp, messages, x, facebook, reddit, linkedIn

    var id: Self { self }

    var name: String {
        switch self {
        case .x: "X"
        case .whatsApp: "WhatsApp"
        case .messages: "Messages"
        case .facebook: "Facebook"
        case .reddit: "Reddit"
        case .linkedIn: "LinkedIn"
        }
    }

    func url(link: URL, text: String) -> URL? {
        let link = link.absoluteString
        return switch self {
        case .x: Self.address("https://twitter.com/intent/tweet", ["url": link, "text": text])
        case .whatsApp: Self.address("https://wa.me/", ["text": text.isEmpty ? link : "\(text) \(link)"])
        case .messages: Self.address("sms:", ["body": text.isEmpty ? link : "\(text) \(link)"])
        case .facebook: Self.address("https://www.facebook.com/sharer/sharer.php", ["u": link])
        case .reddit: Self.address("https://www.reddit.com/submit", ["url": link, "title": text])
        case .linkedIn: Self.address("https://www.linkedin.com/sharing/share-offsite/", ["url": link])
        }
    }

    private static func address(_ page: String, _ query: KeyValuePairs<String, String>) -> URL? {
        guard var parts = URLComponents(string: page) else { return nil }
        parts.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        // A plus sign is legal here and stays, but these pages read it as a space.
        let encoded = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        parts.percentEncodedQuery = encoded
        return parts.url
    }
}
