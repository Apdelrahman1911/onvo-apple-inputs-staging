import Foundation

/// The numbers of the badges. They come with the account status and with every change that the
/// live connection reports, and are shown on the tabs, on Home and on the app icon.
extension Status.Counts {
    /// What the live connection just counted. It always knows better than what is shown.
    mutating func take(_ new: AccountCounts) {
        unreadMessages = new.unreadMessages
        unreadNotifications = new.unreadNotifications
        pendingFollowRequests = new.followRequests
        pendingInbox = new.questions
        archived = new.archivedQuestions
        sent = new.sentQuestions
    }

    /// One number for the icon of the app: everything that the badges inside it add up to.
    var iconBadge: Int { max(0, inboxBadge) + max(0, notificationBadge) }
}

/// Decides between two sources of the same numbers. A status is asked for and takes its time,
/// while live counts, the taps of the person and other answers arrive in between. The later
/// news wins.
struct CountsClock {
    private var turn = 0
    /// The turn of the numbers that are shown.
    private var shownTurn = 0

    /// Something newer than any running request is shown now.
    mutating func changed() { shownTurn = next() }

    /// Remember it when a request starts.
    mutating func asks() -> Int { next() }

    private mutating func next() -> Int {
        turn += 1
        return turn
    }

    /// The status to show, with the numbers of the last one when they are newer.
    mutating func merge(_ answer: Status, askedAt: Int, shown: Status?) -> Status {
        guard askedAt < shownTurn, let shown, shown.user.id == answer.user.id else {
            shownTurn = max(shownTurn, askedAt)
            return answer
        }
        var merged = answer
        merged.counts = shown.counts
        return merged
    }
}
