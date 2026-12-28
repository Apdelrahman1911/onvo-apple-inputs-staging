import Foundation

/// A tapped push notification. Firebase delivers the server's `data` as flat strings.
struct PushLink: Equatable, Sendable {
    /// The account it was sent to. A push for another account of this device is not opened.
    let recipient: String?
    /// Where it leads. The list of notifications when nothing else fits.
    let link: AppLink
    /// The message of a chat the push is about. The chat opens there and not at its end.
    let place: Place?

    struct Place: Equatable, Sendable {
        let chat: ChatID
        let message: String
    }

    init(_ payload: [AnyHashable: Any]) {
        func value(_ key: String) -> String? {
            guard let text = payload[key] as? String, !text.isEmpty else { return nil }
            return text
        }
        recipient = value("recipient_id")
        link = Self.link(type: value("type") ?? "", kind: value("kind"), value) ?? .notifications
        place = value("type") == "message" ? Self.place(kind: value("kind"), value) : nil
    }

    private static func place(kind: String?, _ value: (String) -> String?) -> Place? {
        guard let message = value("target_id") else { return nil }
        switch kind {
        case "dm": return value("actor_id").map { Place(chat: .direct($0), message: message) }
        // Without a group of its own the target is the group, and there is no message to go to.
        case "group": return value("group_id").map { Place(chat: .group($0), message: message) }
        default: return nil
        }
    }

    private static func link(type: String, kind: String?, _ value: (String) -> String?) -> AppLink? {
        let target = value("target_id")
        let actor = value("actor_username") ?? value("actor_id")
        switch type {
        case "reply", "like", "repost", "bookmark":
            return (value("post_id") ?? target).map { .thread(post: $0, message: value("message_id")) }
        case "follow":
            return actor.map { .profile($0, nil) }
        case "story_like": return target.map { .story($0, panel: .likes) }
        case "story_view": return target.map { .story($0, panel: .viewers) }
        case "story_comment": return target.map { .story($0, panel: .comments) }
        case "message":
            switch kind {
            case "dm": return actor.map { .direct($0) } ?? .inbox
            case "group": return (value("group_id") ?? target).map { .group($0) } ?? .inbox
            default: return target.map { .question($0) } ?? .inbox
            }
        case "system":
            switch kind {
            case "game_comment": return value("game").map { .gameReplies($0, comment: value("comment_id")) }
            case "game": return value("game").map { .game($0) }
            case "crew_invite", "crew_joined": return actor.map { .profile($0, nil) }
            case "room_ready":
                if let game = value("game"), let room = value("room_id") { return .room(game: game, id: room) }
                return value("post_id").map { .thread(post: $0, message: value("message_id")) }
                    ?? value("story_id").map { .story($0) }
            default: return nil
            }
        default:
            return nil
        }
    }
}
