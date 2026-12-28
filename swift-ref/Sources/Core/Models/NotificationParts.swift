import Foundation

/// A page of notifications. Rows this build can not name are left out.
struct NotificationPage: Decodable, Sendable {
    let items: [AppNotification]
    let nextCursor: String?
    let hasMore: Bool

    private enum CodingKeys: String, CodingKey { case items, nextCursor, hasMore }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        items = try c.decode([Readable<AppNotification>].self, forKey: .items).compactMap(\.value)
        nextCursor = c.read(.nextCursor)
        hasMore = c.read(.hasMore, or: false)
    }
}

extension AppNotification.Kind {
    /// `detail` is `payload.kind`. Nil for bookmarks, and for messages of the system whose
    /// subject is gone.
    init?(type: String, detail: String?) {
        switch (type, detail) {
        case ("message", _), ("question", _): self = .question
        case ("reply", "answer"): self = .answer
        case ("reply", _): self = .reply
        case ("like", _): self = .like
        case ("follow", _): self = .follow
        case ("repost", _): self = .repost
        case ("story_like", _): self = .storyLike
        case ("story_view", _): self = .storyView
        case ("story_comment", _): self = .storyComment
        case ("system", "game_comment"): self = .gameComment
        case ("plus_gift", _): self = .plusGift
        case ("system", "room_ready"): self = .roomReady
        case ("system", "crew_invite"): self = .crewInvite
        case ("system", "crew_joined"): self = .crewJoined
        default: return nil
        }
    }

    /// A view, a like of a story and a follow have no text of their own. What the server adds
    /// there belongs to something else.
    fileprivate var hasPreview: Bool {
        switch self {
        case .storyLike, .storyView, .follow, .plusGift: false
        default: true
        }
    }
}

extension AppNotification: Decodable {
    private enum CodingKeys: String, CodingKey {
        case id, type, state, actorId, actors, actorCount, destination, targetId, payload, createdAt, updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let payload: Payload? = c.read(.payload)
        let type = try c.decode(String.self, forKey: .type)
        guard let kind = Kind(type: type, detail: payload?.kind) else {
            throw DecodingError.dataCorruptedError(forKey: .type, in: c, debugDescription: "Unknown: \(type)")
        }
        id = try c.decodeFlexibleID(forKey: .id)
        self.kind = kind
        state = c.read(.state, or: .unread)
        targetId = c.readID(.targetId)
        actors = c.readList(.actors, of: Actor.self).map(\.author)
        actorCount = max(1, c.read(.actorCount, or: 1))
        let actorId = c.readID(.actorId)
        isGuest = actorId == nil && actors.isEmpty && [.question, .reply, .answer, .storyComment].contains(kind)

        let isGone = c.contains(.destination) && ((try? c.decodeNil(forKey: .destination)) ?? false)
        if c.contains(.destination) {
            destination = c.read(.destination, as: Target.self)?.destination
        } else {
            // Servers from before typed destinations named only the target.
            destination = Self.destination(kind, target: targetId, actor: actorId ?? actors.first?.id)
        }
        preview = isGone || !kind.hasPreview ? nil : payload?.targetPreview
        targetMediaUrl = isGone ? nil : payload?.targetMediaUrl
        createdAt = c.read(.updatedAt) ?? c.read(.createdAt, or: "")
    }

    private static func destination(_ kind: Kind, target: String?, actor: String?) -> Destination? {
        switch kind {
        case .question: target.map(Destination.question)
        case .reply, .answer, .like, .repost: target.map { .post(id: $0, message: nil) }
        case .follow: actor.map(Destination.profile)
        case .storyLike, .storyView, .storyComment: target.map(Destination.story)
        case .gameComment, .roomReady, .plusGift, .crewInvite, .crewJoined: nil
        }
    }

    private struct Payload: Decodable {
        let kind: String?
        let targetPreview: String?
        let targetMediaUrl: String?

        enum CodingKeys: String, CodingKey { case kind, targetPreview, targetMediaUrl }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            kind = c.readText(.kind)
            targetPreview = c.readText(.targetPreview)
            targetMediaUrl = c.readText(.targetMediaUrl)
        }
    }

    /// The only place where the API calls a display name `name`.
    private struct Actor: Decodable {
        let author: Author

        enum CodingKeys: String, CodingKey { case id, username, name, avatarUrl, avatarUrlLarge }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            author = Author(id: try c.decodeFlexibleID(forKey: .id), username: c.read(.username, or: ""),
                            displayName: c.read(.name), avatarUrl: c.read(.avatarUrl),
                            avatarUrlLarge: c.read(.avatarUrlLarge), marks: try AccountMarks(from: decoder))
        }
    }

    private struct Target: Decodable {
        let destination: Destination?

        enum CodingKeys: String, CodingKey { case type, postId, messageId, username, storyId, game, commentId, order, months }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            let message = c.readID(.messageId)
            destination = switch c.read(.type, or: "") {
            case "post": c.readID(.postId).map { .post(id: $0, message: message) }
            case "profile": c.readText(.username).map(Destination.profile)
            case "story": c.readID(.storyId).map(Destination.story)
            case "inbox": message.map(Destination.question)
            case "gift":
                if let order = c.readText(.order), UUID(uuidString: order) != nil,
                   let months = c.read(.months, as: Int.self), (1...12).contains(months) {
                    Destination.gift(order: order, months: months)
                } else { nil }
            case "game": c.readText(.game).flatMap { game in c.readID(.commentId).map { .game(id: game, comment: $0) } }
            default: nil
            }
        }
    }
}
