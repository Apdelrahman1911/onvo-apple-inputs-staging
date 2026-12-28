import Foundation

/// Parts of an account that can change on the server. The numbers are the API's bit mask.
struct AccountTopics: OptionSet, Sendable, Hashable {
    let rawValue: Int

    static let directMessages = AccountTopics(rawValue: 1)
    static let groups = AccountTopics(rawValue: 2)
    /// Also likes, new followers, replies on games and rooms that opened.
    static let notifications = AccountTopics(rawValue: 4)
    /// Received questions.
    static let questions = AccountTopics(rawValue: 8)
    static let followRequests = AccountTopics(rawValue: 16)

    static let chats: AccountTopics = [.directMessages, .groups]
    static let all: AccountTopics = [.chats, .notifications, .questions, .followRequests]
}

/// The numbers behind the badges.
struct AccountCounts: Equatable, Sendable {
    let unreadMessages: Int
    let unreadNotifications: Int
    let followRequests: Int
    let questions: Int
    let archivedQuestions: Int
    let sentQuestions: Int
}

enum AccountEvent: Equatable, Sendable {
    /// The connection stands. Nothing from before it is repeated.
    case ready(idle: Duration)
    case changed(AccountTopics)
    case counts(AccountCounts)
    case alive
}

/// Gives the frames of `GET /events/stream` their meaning.
///
/// Events are numbered from 0 on every connection, and a sign of life repeats the last
/// number. A gap means that something was lost, so the connection has to start again.
struct AccountEventReader {
    enum Problem: Error { case unexpected, gap }

    private var isReady = false
    /// Nil before the first event, and with older servers that send no numbers.
    private var last: Int?

    mutating func read(_ message: EventStreamParser.Output) throws -> AccountEvent? {
        switch message {
        case .retry:
            return nil
        case .comment(let number):
            guard isReady else { throw Problem.unexpected }
            if let last, Int(number) != last { throw Problem.gap }
            return .alive
        case .event(let event):
            return isReady ? try next(event) : try start(event)
        }
    }

    private mutating func start(_ event: ServerEvent) throws -> AccountEvent {
        guard event.name == "ready", let idle = Int(event.data), (1...600).contains(idle), event.id == nil || event.id == "0"
        else { throw Problem.unexpected }
        isReady = true
        last = event.id == nil ? nil : 0
        return .ready(idle: .seconds(idle))
    }

    private mutating func next(_ event: ServerEvent) throws -> AccountEvent? {
        if let last {
            guard event.id == String(last + 1) else { throw Problem.gap }
            self.last = last + 1
        }
        switch event.name {
        case "change":
            guard let mask = Int(event.data), mask > 0 else { throw Problem.unexpected }
            let topics = AccountTopics(rawValue: mask).intersection(.all)
            // Only topics that this version of the app does not have.
            return topics.isEmpty ? .alive : .changed(topics)
        case "counts":
            let n = try JSONDecoder().decode([Int].self, from: Data(event.data.utf8))
            guard n.count >= 6, n.allSatisfy({ $0 >= 0 }) else { throw Problem.unexpected }
            return .counts(AccountCounts(unreadMessages: n[0], unreadNotifications: n[1], followRequests: n[2],
                                         questions: n[3], archivedQuestions: n[4], sentQuestions: n[5]))
        default:
            return .alive
        }
    }
}
