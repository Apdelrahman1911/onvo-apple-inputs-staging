import Foundation

/// Who can read a post.
enum PostVisibility: String, Codable, Sendable, CaseIterable, Identifiable {
    case `public`, followers, `private`
    var id: String { rawValue }
}

/// What a composer holds. A post carries one thing at most.
enum PostAttachment: Sendable, Equatable {
    /// The file id of a finished upload. It must have the `photoKind` of the draft: the server
    /// refuses another kind.
    case photo(uploadID: String)
    case game(GameShare)
    case catalog(MediaReference)

    fileprivate enum CodingKeys: String, CodingKey { case media, media_type, media_upload_id }

    /// Request bodies are not converted, so the wire names are spelled out.
    fileprivate func encode(into c: inout KeyedEncodingContainer<CodingKeys>) throws {
        switch self {
        case .photo(let id):
            try c.encode("image", forKey: .media_type)
            try c.encode(id, forKey: .media_upload_id)
        case .game(let share): try c.encode(share, forKey: .media)
        case .catalog(let reference): try c.encode(reference, forKey: .media)
        }
    }
}

/// `POST posts`. A post needs text or an attachment.
struct PostDraft: Encodable, Sendable, Equatable {
    var body: String?
    var attachment: PostAttachment?
    var category: String?
    /// Nil leaves the choice to the server, which makes the post public.
    var visibility: PostVisibility?

    static let photoKind = UploadsAPI.Kind.messageMedia
    /// Longest text of a post, in UTF-16 units as the server counts them.
    static let maxLength = 5000

    private enum CodingKeys: String, CodingKey { case body, category, visibility }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(body, forKey: .body)
        try c.encodeIfPresent(category, forKey: .category)
        try c.encodeIfPresent(visibility, forKey: .visibility)
        try encode(attachment, to: encoder)
    }
}

/// `POST messages/reply` and `POST messages/repost`: text with an attachment about a message.
struct MessageDraft: Encodable, Sendable, Equatable {
    /// The question to answer or the post to quote.
    let message_id: Int
    var body: String?
    var attachment: PostAttachment?

    static let photoKind = UploadsAPI.Kind.replyMedia

    private enum CodingKeys: String, CodingKey { case message_id, body }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(message_id, forKey: .message_id)
        try c.encodeIfPresent(body, forKey: .body)
        try encode(attachment, to: encoder)
    }
}

/// `POST messages`: a question for somebody.
struct QuestionDraft: Encodable, Sendable, Equatable {
    /// A username or a user id.
    let recipient: String
    var body: String?
    var isAnonymous = true
    /// A guest can not attach an uploaded picture: uploads need an account.
    var attachment: PostAttachment?
    /// Asks about this post.
    var aboutMessage: Int?

    static let photoKind = UploadsAPI.Kind.messageMedia

    private enum CodingKeys: String, CodingKey { case recipient, body, is_anonymous, quote_message_id }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(recipient, forKey: .recipient)
        try c.encodeIfPresent(body, forKey: .body)
        try c.encode(isAnonymous, forKey: .is_anonymous)
        try c.encodeIfPresent(aboutMessage, forKey: .quote_message_id)
        try encode(attachment, to: encoder)
    }
}

private extension Encodable {
    func encode(_ attachment: PostAttachment?, to encoder: Encoder) throws {
        guard let attachment else { return }
        var c = encoder.container(keyedBy: PostAttachment.CodingKeys.self)
        try attachment.encode(into: &c)
    }
}
