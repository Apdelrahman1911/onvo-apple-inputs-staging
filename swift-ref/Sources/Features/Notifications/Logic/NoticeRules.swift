import Foundation

/// What a row shows and does, apart from its look.
extension AppNotification {
    /// The switch that ends this kind. Reposts and Plus gifts have none.
    var preference: NotificationPreference? {
        switch kind {
        case .question: .messages
        case .reply, .answer: .replies
        case .like: .likes
        case .follow: .followers
        case .repost, .plusGift, .crewInvite, .crewJoined: nil
        case .storyLike: .storyLikes
        case .storyView: .storyViews
        case .storyComment: .storyComments
        case .gameComment: .gameComments
        case .roomReady: .roomReady
        }
    }

    /// The sentence of this kind, with `{names}` in it and a form for one and for several people.
    var sentenceKey: String {
        switch kind {
        case .question: "notice.question"
        case .reply: "notice.reply"
        case .answer: "notice.answer"
        case .like: "notice.like"
        case .follow: "notice.follow"
        case .repost: "notice.repost"
        case .storyLike: "notice.story_like"
        case .storyView: "notice.story_view"
        case .storyComment: "notice.story_comment"
        case .gameComment: "notice.game_comment"
        case .roomReady: "notice.room_ready"
        case .plusGift: "notice.plus_gift"
        case .crewInvite: "notice.crew_invite"
        case .crewJoined: "notice.crew_joined"
        }
    }

    /// The number that chooses the form of the sentence: one, two or many people. Five stands for many, because Slavic
    /// languages use the form of one person for 21, and "Anna and 20 others" is not one person.
    var people: Int {
        switch who {
        case .guest, .someone, .one: 1
        case .two: 2
        case .several, .many: 5
        }
    }

    /// The one person behind it, who can be blocked from here.
    var onlyPerson: Author? {
        guard case .one = who, actors.count == 1, !actors[0].isGuest else { return nil }
        return actors[0]
    }

    /// The post whose notifications can be muted.
    var mutablePost: String? {
        guard case .post = destination else { return nil }
        return targetId
    }

    func with(_ state: State) -> AppNotification {
        var copy = self
        copy.state = state
        return copy
    }

    var date: Date? { RelativeTime.date(from: createdAt) }
}

/// Today and everything before. The rows come sorted by the time that decides this.
struct NoticeDays: Equatable {
    var today: [AppNotification] = []
    var earlier: [AppNotification] = []

    init(_ rows: [AppNotification], now: Date = Date(), calendar: Calendar = .current) {
        let start = calendar.startOfDay(for: now)
        for row in rows {
            // The clock of the phone can be behind the one of the server.
            if let date = row.date, date >= start { today.append(row) } else { earlier.append(row) }
        }
    }
}

extension NotificationFilter {
    /// The chips above the list.
    static let chips: [NotificationFilter] = [.all, .games, .replies, .likes, .follows]

    var titleKey: String { self == .games ? "alerts.filter.games" : "notif.filter.\(rawValue)" }
}
