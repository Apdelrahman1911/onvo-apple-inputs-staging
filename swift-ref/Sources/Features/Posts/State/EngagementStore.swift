import Foundation
import Observation

/// Likes, saves and reposts of this session, by message. Every screen draws its own loaded
/// message through this store, so a tap in a thread shows in the feed, on the profile and in
/// the bookmarks at once.
///
///     engagement.isOn(.like, post)
///     engagement.count(.like, post)
///     engagement.toggle(.like, post, changes: changes)
@MainActor @Observable
final class EngagementStore {
    enum Kind: CaseIterable, Hashable, Sendable { case like, save, repost }

    typealias Send = @MainActor (Kind, String, Bool) async throws -> Void

    private struct Key: Hashable {
        let message: String
        let kind: Kind
    }

    private struct Entry {
        var wanted: Bool
        var confirmed: Bool
        var settledAt: Date
        var sending = false
    }

    private var entries: [Key: Entry] = [:]
    @ObservationIgnored private var isOver = false

    /// What this person looked at, for the ranking.
    @ObservationIgnored let events: FeedEventReporter
    /// Posts, unsent replies and answers on their way, which outlive the screen of a thread.
    let threads: ThreadShelf

    @ObservationIgnored private let send: Send
    @ObservationIgnored private let failed: @MainActor (Kind, any Error) -> Void

    init(events: FeedEventReporter, threads: ThreadShelf, send: @escaping Send,
         failed: @escaping @MainActor (Kind, any Error) -> Void) {
        self.events = events
        self.threads = threads
        self.send = send
        self.failed = failed
    }

    /// This login is over. Requests go out with the sign-in of the moment, so nothing that still
    /// waits here may be sent for the next person.
    func end() {
        isOver = true
        threads.end()
        Task { [events] in await events.end() }
    }

    func isOn(_ kind: Kind, _ message: Message) -> Bool {
        entries[Key(message: message.id, kind: kind)]?.wanted ?? message.viewer[kind]
    }

    /// The loaded number, corrected by the viewer's own change.
    func count(_ kind: Kind, _ message: Message) -> Int {
        let was = message.viewer[kind], now = isOn(kind, message)
        return max(0, message.counts[kind] + (was == now ? 0 : now ? 1 : -1))
    }

    /// Changes at once and sends one request at a time. The last tap wins.
    /// - Parameter changes: hears about it when the message turns out to be gone.
    func toggle(_ kind: Kind, _ message: Message, changes: PostChanges? = nil) {
        guard !isOver else { return }
        let key = Key(message: message.id, kind: kind), was = message.viewer[kind]
        var entry = entries[key] ?? Entry(wanted: was, confirmed: was, settledAt: .distantPast)
        entry.wanted.toggle()
        let isIdle = !entry.sending
        entry.sending = true
        entries[key] = entry
        guard isIdle else { return }
        Task {
            if await run(key) { changes?.postGone(message) }
        }
    }

    /// A page that was asked for after the last confirmed change is newer than this store, for
    /// example when the same person took the like back on another device. The entry stays: other
    /// screens still hold a message from before the change.
    func adopt(_ messages: [Message], requestedAt: Date) {
        for message in messages {
            for kind in Kind.allCases {
                let key = Key(message: message.id, kind: kind)
                guard let entry = entries[key], !entry.sending, entry.settledAt < requestedAt else { continue }
                let value = message.viewer[kind]
                entries[key] = Entry(wanted: value, confirmed: value, settledAt: requestedAt)
            }
        }
    }

    /// Returns whether the message no longer exists.
    private func run(_ key: Key) async -> Bool {
        var isGone = false
        while !isOver, let entry = entries[key], entry.wanted != entry.confirmed {
            let target = entry.wanted
            do {
                try await send(key.kind, key.message, target)
                entries[key]?.confirmed = target
            } catch {
                guard !isOver else { return false }
                entries[key]?.wanted = entry.confirmed
                isGone = (error as? APIError)?.httpStatus == 404
                failed(key.kind, error)
            }
        }
        entries[key]?.sending = false
        entries[key]?.settledAt = Date()
        return isGone
    }
}

extension Message.Viewer {
    subscript(kind: EngagementStore.Kind) -> Bool {
        switch kind {
        case .like: liked
        case .save: bookmarked
        case .repost: reposted
        }
    }
}

extension Message.Counts {
    subscript(kind: EngagementStore.Kind) -> Int {
        switch kind {
        case .like: likes
        case .save: bookmarks
        case .repost: reposts
        }
    }
}
