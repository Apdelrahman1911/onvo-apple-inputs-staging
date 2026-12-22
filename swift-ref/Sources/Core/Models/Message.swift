import Foundation

/// The wire shape for posts/answers/replies/quotes and inbox questions
/// (`types.ts`). Shared by feeds, threads, inbox, DMs. Decoded with
/// `convertFromSnakeCase`, so CodingKeys are camelCase.
struct Message: Codable, Sendable, Identifiable, Equatable {
    let id: String
    let postId: String?
    let parentMessageId: String?
    let quoteMessageId: String?
    let body: String?
    let mediaType: String?
    let mediaUrl: String?
    let media: AnyCodable?
    let isAnonymous: Bool
    let isReply: Bool
    let isRoot: Bool?  // nil on older API responses
    var visibility: String? = nil
    var isPublic: Bool { (visibility ?? "public") == "public" }
    var canRepost: Bool { isPublic && isRoot != false && postId != nil }
    let isSeen: Bool
    var isArchived: Bool = false
    let senderVuse: String?
    /// Platform moderation: content auto-flagged as harmful is shown blurred
    /// behind a label until the recipient reveals it.
    let flagged: Bool
    let flaggedReason: String?
    /// True if the viewer has blocked this anonymous sender (inbox) — drives the
    /// Block/Unblock toggle + a "blocked" marker.
    let senderMuted: Bool
    let author: Author?
    let repostedBy: Author?
    var counts: Counts          // var: optimistic engagement updates in place
    var viewer: Viewer
    let question: Question?
    let quote: Quote?
    let senderHint: SenderHint?
    let sentStatus: SentStatus?
    let category: String?
    let createdAt: String

    struct Counts: Codable, Sendable, Equatable {
        var likes: Int = 0
        var reposts: Int = 0
        var replies: Int = 0
        var bookmarks: Int = 0
        init(likes: Int = 0, reposts: Int = 0, replies: Int = 0, bookmarks: Int = 0) {
            self.likes = likes; self.reposts = reposts; self.replies = replies; self.bookmarks = bookmarks
        }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            likes = try c.decodeIfPresent(Int.self, forKey: .likes) ?? 0
            reposts = try c.decodeIfPresent(Int.self, forKey: .reposts) ?? 0
            replies = try c.decodeIfPresent(Int.self, forKey: .replies) ?? 0
            bookmarks = try c.decodeIfPresent(Int.self, forKey: .bookmarks) ?? 0
        }
    }

    struct Viewer: Codable, Sendable, Equatable {
        var liked: Bool = false
        var bookmarked: Bool = false
        var reposted: Bool = false
        init(liked: Bool = false, bookmarked: Bool = false, reposted: Bool = false) {
            self.liked = liked; self.bookmarked = bookmarked; self.reposted = reposted
        }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            liked = try c.decodeIfPresent(Bool.self, forKey: .liked) ?? false
            bookmarked = try c.decodeIfPresent(Bool.self, forKey: .bookmarked) ?? false
            reposted = try c.decodeIfPresent(Bool.self, forKey: .reposted) ?? false
        }
    }

    /// Originating inbox question for a published answer (Q→A model).
    ///
    /// `author` is always populated by the API — the canned guest identity when
    /// the question was anonymous, the real sender otherwise. Clients render
    /// `author.name` / `author.avatarUrl` uniformly; there is no client-side
    /// "if anonymous" branch and no hardcoded name/avatar for a guest. Plus
    /// gating lives on `senderHint` (locked-vs-revealed for anon), not on
    /// whether identity fields exist here.
    struct Question: Codable, Sendable, Equatable {
        let id: String
        let body: String?
        let createdAt: String
        let senderVuse: String?
        let isAnonymous: Bool
        let author: Author?
        let mediaType: String?
        let mediaUrl: String?
        let media: AnyCodable?
        enum CodingKeys: String, CodingKey { case id, body, createdAt, senderVuse, isAnonymous, author, mediaType, mediaUrl, media }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decodeFlexibleID(forKey: .id)
            body = try c.decodeIfPresent(String.self, forKey: .body)
            createdAt = try c.decodeIfPresent(String.self, forKey: .createdAt) ?? ""
            senderVuse = try c.decodeIfPresent(String.self, forKey: .senderVuse)
            isAnonymous = try c.decodeIfPresent(Bool.self, forKey: .isAnonymous) ?? true
            mediaType = try c.decodeIfPresent(String.self, forKey: .mediaType)
            mediaUrl = try c.decodeIfPresent(String.self, forKey: .mediaUrl)
            media = try c.decodeIfPresent(AnyCodable.self, forKey: .media)
            author = try c.decodeIfPresent(Author.self, forKey: .author)
        }
    }

    /// A quoted post (Twitter-style quote).
    struct Quote: Codable, Sendable, Equatable {
        let id: String
        let postId: String?
        let body: String?
        let isAnonymous: Bool
        let author: Author?
        enum CodingKeys: String, CodingKey { case id, postId, body, isAnonymous, author }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decodeFlexibleID(forKey: .id)
            postId = try c.decodeFlexibleIDIfPresent(forKey: .postId)
            body = try c.decodeIfPresent(String.self, forKey: .body)
            isAnonymous = try c.decodeIfPresent(Bool.self, forKey: .isAnonymous) ?? false
            author = try c.decodeIfPresent(Author.self, forKey: .author)
        }
    }

    enum CodingKeys: String, CodingKey {
        case id, postId, parentMessageId, quoteMessageId, body, mediaType, mediaUrl, media
        case isAnonymous, isReply, isRoot, visibility, isSeen, isArchived, senderVuse, flagged, flaggedReason, senderMuted, author, repostedBy
        case counts, viewer, question, quote, senderHint, sentStatus, category, createdAt
    }

    /// Memberwise init for synthetic/preview messages (e.g. the guest question).
    init(id: String, postId: String? = nil, parentMessageId: String? = nil,
         quoteMessageId: String? = nil, body: String? = nil, mediaType: String? = nil,
         mediaUrl: String? = nil, media: AnyCodable? = nil, isAnonymous: Bool = false,
         isReply: Bool = false, isRoot: Bool? = nil, isSeen: Bool = false, senderVuse: String? = nil,
         author: Author? = nil, repostedBy: Author? = nil, counts: Counts = Counts(),
         viewer: Viewer = Viewer(), question: Question? = nil, quote: Quote? = nil,
         senderHint: SenderHint? = nil, sentStatus: SentStatus? = nil, category: String? = nil, createdAt: String = "",
         flagged: Bool = false, flaggedReason: String? = nil, senderMuted: Bool = false) {
        self.id = id; self.postId = postId; self.parentMessageId = parentMessageId
        self.quoteMessageId = quoteMessageId; self.body = body; self.mediaType = mediaType
        self.mediaUrl = mediaUrl; self.media = media; self.isAnonymous = isAnonymous
        self.isReply = isReply; self.isRoot = isRoot; self.isSeen = isSeen; self.senderVuse = senderVuse
        self.flagged = flagged; self.flaggedReason = flaggedReason; self.senderMuted = senderMuted
        self.author = author; self.repostedBy = repostedBy; self.counts = counts
        self.viewer = viewer; self.question = question; self.quote = quote
        self.senderHint = senderHint; self.sentStatus = sentStatus; self.category = category; self.createdAt = createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeFlexibleID(forKey: .id)
        postId = try c.decodeFlexibleIDIfPresent(forKey: .postId)
        parentMessageId = try c.decodeFlexibleIDIfPresent(forKey: .parentMessageId)
        quoteMessageId = try c.decodeFlexibleIDIfPresent(forKey: .quoteMessageId)
        body = try c.decodeIfPresent(String.self, forKey: .body)
        mediaType = try c.decodeIfPresent(String.self, forKey: .mediaType)
        mediaUrl = try c.decodeIfPresent(String.self, forKey: .mediaUrl)
        media = try c.decodeIfPresent(AnyCodable.self, forKey: .media)
        isAnonymous = try c.decodeIfPresent(Bool.self, forKey: .isAnonymous) ?? false
        isRoot = try c.decodeIfPresent(Bool.self, forKey: .isRoot)
        visibility = try c.decodeIfPresent(String.self, forKey: .visibility)
        isReply = try c.decodeIfPresent(Bool.self, forKey: .isReply) ?? false
        isSeen = try c.decodeIfPresent(Bool.self, forKey: .isSeen) ?? false
        isArchived = try c.decodeIfPresent(Bool.self, forKey: .isArchived) ?? false
        senderVuse = try c.decodeIfPresent(String.self, forKey: .senderVuse)
        flagged = try c.decodeIfPresent(Bool.self, forKey: .flagged) ?? false
        flaggedReason = try c.decodeIfPresent(String.self, forKey: .flaggedReason)
        senderMuted = try c.decodeIfPresent(Bool.self, forKey: .senderMuted) ?? false
        author = try c.decodeIfPresent(Author.self, forKey: .author)
        repostedBy = try c.decodeIfPresent(Author.self, forKey: .repostedBy)
        counts = try c.decodeIfPresent(Counts.self, forKey: .counts) ?? Counts()
        viewer = try c.decodeIfPresent(Viewer.self, forKey: .viewer) ?? Viewer()
        question = try c.decodeIfPresent(Question.self, forKey: .question)
        quote = try c.decodeIfPresent(Quote.self, forKey: .quote)
        senderHint = try c.decodeIfPresent(SenderHint.self, forKey: .senderHint)
        sentStatus = try c.decodeIfPresent(SentStatus.self, forKey: .sentStatus)
        category = try c.decodeIfPresent(String.self, forKey: .category)
        createdAt = try c.decodeIfPresent(String.self, forKey: .createdAt) ?? ""
    }

}

/// onvo Plus "sender hint" for an anonymous question — discriminated by `state`.
enum SenderHint: Codable, Sendable, Equatable {
    case locked
    case revealed(id: String?, country: String?, device: String?)

    enum CodingKeys: String, CodingKey { case state, id, country, device }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let state = try c.decodeIfPresent(String.self, forKey: .state) ?? "locked"
        if state == "revealed" {
            self = .revealed(
                id: try c.decodeIfPresent(String.self, forKey: .id),
                country: try c.decodeIfPresent(String.self, forKey: .country),
                device: try c.decodeIfPresent(String.self, forKey: .device)
            )
        } else {
            self = .locked
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .locked:
            try c.encode("locked", forKey: .state)
        case let .revealed(id, country, device):
            try c.encode("revealed", forKey: .state)
            try c.encodeIfPresent(id, forKey: .id)
            try c.encodeIfPresent(country, forKey: .country)
            try c.encodeIfPresent(device, forKey: .device)
        }
    }

    var isLocked: Bool { if case .locked = self { return true }; return false }
}

/// Delivery state of a question the caller SENT (Sent tab). `seen` is Plus-only.
struct SentStatus: Codable, Sendable, Equatable {
    let answered: Bool
    let receipt: SentReceipt
}

enum SentReceipt: Codable, Sendable, Equatable {
    case locked
    case revealed(status: DeliveryStatus)

    enum DeliveryStatus: String, Codable, Sendable { case sent, delivered, seen }
    enum CodingKeys: String, CodingKey { case state, status }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let state = try c.decodeIfPresent(String.self, forKey: .state) ?? "locked"
        if state == "revealed" {
            self = .revealed(status: try c.decodeIfPresent(DeliveryStatus.self, forKey: .status) ?? .sent)
        } else {
            self = .locked
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .locked: try c.encode("locked", forKey: .state)
        case let .revealed(status):
            try c.encode("revealed", forKey: .state)
            try c.encode(status, forKey: .status)
        }
    }
}
