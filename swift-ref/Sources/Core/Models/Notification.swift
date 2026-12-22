import Foundation

enum NotificationType: String, Sendable {
    case question, follow, reply, like, repost
    case storyLike = "story_like"
    case storyView = "story_view"
    case storyComment = "story_comment"
}

/// Client-facing notification (`models.ts`). Camel-cased fields are derived in
/// the adapter from the raw API DTO. `actors` is a sample (≤3), empty for guest.
struct AppNotification: Identifiable, Sendable, Equatable {
    let id: String
    let type: NotificationType
    let actors: [Author]
    let actorCount: Int
    let isGuest: Bool
    let postId: String?
    let messageId: String?
    let profileTarget: String?
    let inboxId: String?
    var available: Bool { postId != nil || profileTarget != nil || storyId != nil || inboxId != nil }
    let storyId: String?
    let preview: String?
    /// First media URL of the target post, for the trailing row thumbnail.
    let targetMediaUrl: String?
    let createdAt: String
    var read: Bool
}

/// Raw notification DTO (`adapters.ts` ApiNotification) → mapped to `AppNotification`.
struct ApiNotification: Decodable, Sendable {
    struct Actor: Decodable, Sendable {
        let id: String
        let name: String?
        let username: String?
        let avatarUrl: String?
        let avatarUrlLarge: String?
        enum CodingKeys: String, CodingKey { case id, name, username, avatarUrl, avatarUrlLarge }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decodeFlexibleID(forKey: .id)
            username = try c.decodeIfPresent(String.self, forKey: .username)
            name = try c.decodeIfPresent(String.self, forKey: .name)
            avatarUrl = try c.decodeIfPresent(String.self, forKey: .avatarUrl)
            avatarUrlLarge = try c.decodeIfPresent(String.self, forKey: .avatarUrlLarge)
        }
    }
    let id: String
    let type: String
    let state: String
    let actorId: String?
    let targetId: String?
    struct Destination: Decodable, Sendable {
        let type: String
        let postId: String?
        let messageId: String?
        let username: String?
        let storyId: String?

        enum CodingKeys: String, CodingKey { case type, postId, messageId, username, storyId }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            type = try c.decode(String.self, forKey: .type)
            postId = try c.decodeFlexibleIDIfPresent(forKey: .postId)
            messageId = try c.decodeFlexibleIDIfPresent(forKey: .messageId)
            username = try c.decodeIfPresent(String.self, forKey: .username)
            storyId = try c.decodeFlexibleIDIfPresent(forKey: .storyId)
        }
    }
    let destination: Destination?
    let hasDestination: Bool
    let actors: [Actor]
    let actorCount: Int
    let payload: AnyCodable?
    let createdAt: String

    enum CodingKeys: String, CodingKey {
        case id, type, state, actorId, targetId, destination, actors, actorCount, payload, createdAt, updatedAt
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeFlexibleID(forKey: .id)
        type = try c.decodeIfPresent(String.self, forKey: .type) ?? ""
        state = try c.decodeIfPresent(String.self, forKey: .state) ?? "unread"
        actorId = try c.decodeFlexibleIDIfPresent(forKey: .actorId)
        targetId = try c.decodeFlexibleIDIfPresent(forKey: .targetId)
        hasDestination = c.contains(.destination)
        destination = try? c.decode(Destination.self, forKey: .destination)
        actors = try c.decodeIfPresent([Actor].self, forKey: .actors) ?? []
        actorCount = try c.decodeIfPresent(Int.self, forKey: .actorCount) ?? 0
        payload = try c.decodeIfPresent(AnyCodable.self, forKey: .payload)
        createdAt = try c.decodeIfPresent(String.self, forKey: .updatedAt) ?? c.decodeIfPresent(String.self, forKey: .createdAt) ?? ""
    }

    /// Port of `dtoToNotification`. Returns nil for unmapped types (bookmark/system).
    func toNotification() -> AppNotification? {
        guard let mapped = Self.typeMap[type] else { return nil }
        let isStory = mapped == .storyLike || mapped == .storyView || mapped == .storyComment
        // Only like/reply/repost target a post/thread (matches web adapters.ts).
        // question routes to the inbox, follow to the profile — neither carries postId.
        let isPostTarget = mapped == .like || mapped == .reply || mapped == .repost
        let mappedActors = actors.map {
            Author(id: $0.id, username: $0.username ?? "", displayName: $0.name,
                   avatarUrl: $0.avatarUrl, avatarUrlLarge: $0.avatarUrlLarge)
        }
        let isGuest = actorId == nil && (mapped == .question || mapped == .reply || mapped == .storyComment)
        // Explicit null means deleted or no longer accessible. Only use the
        // legacy fields when the server predates typed destinations.
        let post = hasDestination ? (destination?.type == "post" ? destination?.postId : nil) : targetId
        let story = hasDestination ? (destination?.type == "story" ? destination?.storyId : nil) : targetId
        let follower = hasDestination ? (destination?.type == "profile" ? destination?.username : nil)
            : (actorId ?? actors.first?.id)
        let obj = hasDestination && destination == nil ? nil : payload?.value.object
        // Only content-bearing notifications carry a text snippet. A view / like /
        // follow has no text of its own, so we must NOT surface any snippet the
        // server attaches to it — otherwise a sibling comment on the same story
        // leaks its text onto the "viewed/liked your story" rows.
        let carriesPreview: Bool = switch mapped {
        case .storyComment, .question, .reply, .like, .repost: true
        case .storyView, .storyLike, .follow: false
        }
        return AppNotification(
            id: id,
            type: mapped,
            actors: isGuest ? [] : mappedActors,
            actorCount: actorCount,
            isGuest: isGuest,
            postId: isPostTarget ? post : nil,
            messageId: isPostTarget ? destination?.messageId : nil,
            profileTarget: mapped == .follow ? follower : nil,
            inboxId: mapped == .question ? (hasDestination ? (destination?.type == "inbox" ? destination?.messageId : nil) : targetId) : nil,
            storyId: isStory ? story : nil,
            // Server enriches engagement notifications with the target's snippet/media.
            preview: carriesPreview ? (obj?["target_preview"]?.string ?? obj?["preview"]?.string) : nil,
            targetMediaUrl: obj?["target_media_url"]?.string,
            createdAt: createdAt,
            read: state != "unread"
        )
    }

    private static let typeMap: [String: NotificationType] = [
        "message": .question, "question": .question,
        "reply": .reply, "like": .like, "follow": .follow, "repost": .repost,
        "story_like": .storyLike, "story_view": .storyView, "story_comment": .storyComment,
    ]
}
