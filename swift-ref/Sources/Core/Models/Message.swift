import Foundation

/// The wire shape of posts, answers, comments, quotes and questions. Feeds, threads, the
/// question inbox and profiles all send it.
struct Message: Codable, Sendable, Identifiable, Equatable {
    let id: String
    /// Nil for a question that is not answered yet.
    let postId: String?
    let parentMessageId: String?
    let quoteMessageId: String?
    let body: String?
    /// "image/…" for an uploaded picture, "game", "movie" or "song" for `attachment`.
    let mediaType: String?
    let mediaUrl: String?
    let attachment: PostMedia?
    let isAnonymous: Bool
    let isReply: Bool
    /// True for the one message that is the post. Nil in responses from before June 2026.
    let isRoot: Bool?
    let visibility: String?
    let isSeen: Bool
    let isArchived: Bool
    let senderVuse: String?
    /// Recipient-scoped inbox name. The separate moderation key stays private.
    let senderLabel: String?
    /// Harmful content that stays covered until the reader asks for it.
    let flagged: Bool
    let flaggedReason: String?
    /// The viewer blocked the anonymous sender of this question.
    let senderMuted: Bool
    let author: Author?
    let repostedBy: Author?
    var counts: Counts
    var viewer: Viewer
    /// The question this post answers.
    let question: Question?
    let quote: Quote?
    /// The parent of a comment in a list without the thread around it.
    let replyTo: ReplyTo?
    /// On anonymous questions the viewer received. Anonymous replies in a thread have one too, for
    /// every reader, with an id and no place.
    let senderHint: SenderHint?
    /// Only on questions the viewer sent.
    let sentStatus: SentStatus?
    let category: String?
    let createdAt: String
    let lastActivityAt: String?

    init(id: String, postId: String? = nil, parentMessageId: String? = nil,
         quoteMessageId: String? = nil, body: String? = nil, mediaType: String? = nil,
         mediaUrl: String? = nil, attachment: PostMedia? = nil, isAnonymous: Bool = false,
         isReply: Bool = false, isRoot: Bool? = nil, visibility: String? = nil, isSeen: Bool = false,
         isArchived: Bool = false, senderVuse: String? = nil, author: Author? = nil, repostedBy: Author? = nil,
         counts: Counts = Counts(), viewer: Viewer = Viewer(), question: Question? = nil, quote: Quote? = nil,
         replyTo: ReplyTo? = nil, senderHint: SenderHint? = nil, sentStatus: SentStatus? = nil,
         category: String? = nil, createdAt: String = "", lastActivityAt: String? = nil,
         flagged: Bool = false, flaggedReason: String? = nil, senderMuted: Bool = false, senderLabel: String? = nil) {
        self.id = id
        self.postId = postId
        self.parentMessageId = parentMessageId
        self.quoteMessageId = quoteMessageId
        self.body = body
        self.mediaType = mediaType
        self.mediaUrl = mediaUrl
        self.attachment = attachment
        self.isAnonymous = isAnonymous
        self.isReply = isReply
        self.isRoot = isRoot
        self.visibility = visibility
        self.isSeen = isSeen
        self.isArchived = isArchived
        self.senderVuse = senderVuse
        self.senderLabel = senderLabel
        self.flagged = flagged
        self.flaggedReason = flaggedReason
        self.senderMuted = senderMuted
        self.author = author
        self.repostedBy = repostedBy
        self.counts = counts
        self.viewer = viewer
        self.question = question
        self.quote = quote
        self.replyTo = replyTo
        self.senderHint = senderHint
        self.sentStatus = sentStatus
        self.category = category
        self.createdAt = createdAt
        self.lastActivityAt = lastActivityAt
    }
}

extension Message {
    private enum CodingKeys: String, CodingKey {
        case id, postId, parentMessageId, quoteMessageId, body, mediaType, mediaUrl, attachment = "media"
        case isAnonymous, isReply, isRoot, visibility, isSeen, isArchived, senderVuse, flagged, flaggedReason
        case senderMuted, senderLabel, author, repostedBy, counts, viewer, question, quote, replyTo, senderHint, sentStatus
        case category, createdAt, lastActivityAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeFlexibleID(forKey: .id)
        postId = c.readID(.postId)
        parentMessageId = c.readID(.parentMessageId)
        quoteMessageId = c.readID(.quoteMessageId)
        body = c.read(.body)
        mediaType = c.read(.mediaType)
        mediaUrl = c.read(.mediaUrl)
        attachment = c.read(.attachment)
        isAnonymous = c.read(.isAnonymous, or: false)
        isReply = c.read(.isReply, or: false)
        isRoot = c.read(.isRoot)
        visibility = c.read(.visibility)
        isSeen = c.read(.isSeen, or: false)
        isArchived = c.read(.isArchived, or: false)
        senderVuse = c.read(.senderVuse)
        senderLabel = c.read(.senderLabel)
        flagged = c.read(.flagged, or: false)
        flaggedReason = c.read(.flaggedReason)
        senderMuted = c.read(.senderMuted, or: false)
        author = c.read(.author)
        repostedBy = c.read(.repostedBy)
        counts = c.read(.counts, or: Counts())
        viewer = c.read(.viewer, or: Viewer())
        question = c.read(.question)
        quote = c.read(.quote)
        replyTo = c.read(.replyTo)
        senderHint = c.read(.senderHint)
        sentStatus = c.read(.sentStatus)
        category = c.read(.category)
        createdAt = c.read(.createdAt, or: "")
        lastActivityAt = c.read(.lastActivityAt)
    }
}

extension Message {
    /// Who can read it. An audience this build does not know counts as private.
    var audience: PostVisibility {
        guard let visibility else { return .public }
        return PostVisibility(rawValue: visibility) ?? .private
    }

    var isPublic: Bool { audience == .public }
    /// The server refuses reposts of comments and of posts for a smaller audience.
    var canRepost: Bool { isPublic && isRoot != false && postId != nil }
    /// The game, invitation or room on this message.
    var game: GameRef? { attachment?.game }

    /// The attachment as `MediaEmbed` takes it.
    var media: AnyCodable? { attachment?.legacy }
}
