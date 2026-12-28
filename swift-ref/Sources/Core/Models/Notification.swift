import Foundation

/// One row of the notification list. The server groups events of one kind about one thing.
struct AppNotification: Identifiable, Sendable, Equatable {
    enum Kind: String, Sendable, CaseIterable {
        case question, reply, answer, like, follow, repost
        case storyLike, storyView, storyComment, gameComment, roomReady, plusGift, crewInvite, crewJoined
    }

    /// Where a tap leads. The server works it out for this viewer on every read.
    enum Destination: Sendable, Equatable {
        case post(id: String, message: String?)
        case profile(username: String)
        case story(id: String)
        case question(id: String)
        case game(id: String, comment: String)
        case gift(order: String, months: Int)
    }

    enum State: String, Codable, Sendable { case unread, seen, read }

    let id: String
    let kind: Kind
    var state: State
    /// Three people at most, newest first. Empty for a guest or a hidden person.
    let actors: [Author]
    /// Counts events, not people: three replies of one person count as three.
    let actorCount: Int
    let isGuest: Bool
    /// Nil when the content was deleted, has ended or is closed to the viewer.
    let destination: Destination?
    /// The post, message or story this is about. Takes the "mute this" action.
    let targetId: String?
    /// The start of the text it is about.
    let preview: String?
    /// A picture of the post it is about.
    let targetMediaUrl: String?
    /// The list is sorted by this time. A grouped row moves up with each event.
    let createdAt: String
}

/// `GET notifications?filter=`.
enum NotificationFilter: String, CaseIterable, Sendable {
    case all, engaged, updates, replies, likes, follows, games
}

extension AppNotification {
    /// Who did it, without inventing people.
    enum Who: Sendable, Equatable {
        case guest, someone
        case one(String), two(String, String), several(String, String), many(String, others: Int)
    }

    var who: Who {
        let names = actors.map(\.name).filter { !$0.isEmpty }
        guard let first = names.first else { return isGuest ? .guest : .someone }
        switch kind {
        case .reply, .answer, .storyComment, .repost, .question, .gameComment, .roomReady, .plusGift, .crewInvite, .crewJoined:
            // One person can do these again and again. The server keeps three different
            // people, so fewer than three names is everybody.
            return names.count == 1 ? .one(first) : names.count == 2 ? .two(first, names[1]) : .several(first, names[1])
        case .like, .follow, .storyLike, .storyView:
            let people = max(actorCount, names.count)
            if people == 1 { return .one(first) }
            return people == 2 && names.count == 2 ? .two(first, names[1]) : .many(first, others: people - 1)
        }
    }
}
