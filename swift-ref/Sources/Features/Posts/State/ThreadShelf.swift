import Foundation
import Observation

/// An answer on its way. It shows at once, dimmed, and turns into the stored reply.
struct PendingReply: Identifiable, Equatable, Sendable {
    enum State: Equatable, Sendable {
        case waiting, sending
        /// The date is the earliest moment for another attempt.
        case failed(retryAt: Date?)
    }

    let id: UUID
    let postID: String
    let parentID: String
    let body: String
    /// Who it will come from, or the guest.
    let author: Author
    let writtenAt: Date
    fileprivate(set) var state = State.waiting
    /// The connection broke after the request left, so the server may have it.
    fileprivate(set) var mayHaveArrived = false

    init(id: UUID = UUID(), postID: String, parentID: String, body: String, author: Author, writtenAt: Date = Date()) {
        self.id = id
        self.postID = postID
        self.parentID = parentID
        self.body = body
        self.author = author
        self.writtenAt = writtenAt
    }

    var isAnonymous: Bool { author.isGuest }

    var hasFailed: Bool {
        if case .failed = state { return true }
        return false
    }
}

/// What outlives the screen of a thread within one login: posts that were seen, so a thread
/// opens with its post, unsent text, and replies on their way.
@MainActor @Observable
final class ThreadShelf {
    struct Draft: Equatable {
        var text = ""
        /// The reply it answers. Nil for the post itself.
        var target: Message?
    }

    typealias Send = @Sendable (PendingReply) async throws -> Message
    typealias Find = @Sendable (PendingReply) async -> Message?

    /// Replies that are not stored yet, by post.
    private(set) var pending: [String: [PendingReply]] = [:]
    /// Anonymous replies of this person. They come back as the guest's.
    private(set) var ownGuestReplies: Set<String> = []

    /// The thread that opens next starts with the keyboard up.
    @ObservationIgnored var startsReply: String?
    @ObservationIgnored private var posts: [String: Message] = [:]
    @ObservationIgnored private var order: [String] = []
    @ObservationIgnored private let unsent: UnsentReplies
    @ObservationIgnored private var isSending = false
    @ObservationIgnored private var isOver = false
    @ObservationIgnored private var listener: Task<Void, Never>?
    @ObservationIgnored private let send: Send
    @ObservationIgnored private let find: Find

    /// - Parameter find: looks for a reply that may have arrived although its answer was lost.
    init(unsent: UnsentReplies = UnsentReplies(), send: @escaping Send, find: @escaping Find) {
        self.unsent = unsent
        self.send = send
        self.find = find
    }

    /// The login is over. A reply that still waits must not go out under the next name, so its text
    /// becomes a draft again. Whether drafts stay is up to the owner of `UnsentReplies`.
    func end() {
        isOver = true
        // A draft has no sender, so an anonymous text would go out under the person's own name.
        for reply in pending.values.joined().sorted(by: { $0.writtenAt < $1.writtenAt }) where !reply.isAnonymous {
            unsent.putBack(reply.body, for: reply.postID)
        }
        listener?.cancel()
        pending = [:]
        ownGuestReplies = []
        posts = [:]
        order = []
        startsReply = nil
    }

    // MARK: Known posts

    func remember(_ messages: [Message]) {
        for message in messages where !message.isComment {
            guard let post = message.postId, !post.isEmpty else { continue }
            if posts[post] == nil { order.append(post) }
            posts[post] = message
        }
        while order.count > 80 { posts[order.removeFirst()] = nil }
    }

    func post(_ id: String) -> Message? { posts[id] }

    /// Keeps the known posts up to date for the rest of the login. Later calls change nothing.
    func follow(_ changes: PostChanges) {
        guard listener == nil else { return }
        let updates = changes.updates()
        listener = Task { [weak self] in
            for await change in updates { self?.apply(change) }
        }
    }

    private func apply(_ change: PostChanges.Change) {
        for (id, message) in posts {
            guard let new = message.after(change) else {
                forget(id)
                continue
            }
            posts[id] = new
        }
    }

    func forget(_ post: String) {
        posts[post] = nil
        order.removeAll { $0 == post }
    }

    // MARK: Drafts

    func draft(for post: String) -> Draft { unsent.draft(for: post) }
    func keep(_ draft: Draft, for post: String) { unsent.keep(draft, for: post) }

    // MARK: Sending

    /// One request at a time: the server allows five in ten seconds, refused ones included.
    func send(_ reply: PendingReply, changes: PostChanges?) {
        pending[reply.postID, default: []].append(reply)
        run(changes)
    }

    func retry(_ reply: PendingReply, changes: PostChanges?) {
        update(reply) { $0.state = .waiting }
        run(changes)
    }

    /// Gives the reply back, so its text can return to the field.
    func cancel(_ reply: PendingReply) {
        pending[reply.postID]?.removeAll { $0.id == reply.id }
    }

    private func run(_ changes: PostChanges?) {
        guard !isOver, !isSending, let next = pending.values.joined().filter({ $0.state == .waiting })
            .min(by: { $0.writtenAt < $1.writtenAt }) else { return }
        isSending = true
        update(next) { $0.state = .sending }
        Task {
            await deliver(next, changes)
            isSending = false
            run(changes)
        }
    }

    private func deliver(_ reply: PendingReply, _ changes: PostChanges?) async {
        do {
            var stored: Message?
            if reply.mayHaveArrived { stored = await lookFor(reply) }
            if stored == nil { stored = try await send(reply) }
            if let stored { arrived(stored, for: reply, changes) }
        } catch {
            guard !isOver else { return }
            let status = (error as? APIError)?.httpStatus ?? 0
            let isUnclear = status == 0 || status >= 500
            if isUnclear, let stored = await lookFor(reply) { return arrived(stored, for: reply, changes) }
            update(reply) {
                $0.state = .failed(retryAt: status == 429 ? Date().addingTimeInterval(10) : nil)
                $0.mayHaveArrived = isUnclear
            }
            if status == 404 { changes?.post(.threadChanged(postID: reply.postID)) }
        }
    }

    /// An anonymous reply can not be recognized. There the person decides whether to try again.
    private func lookFor(_ reply: PendingReply) async -> Message? {
        reply.isAnonymous ? nil : await find(reply)
    }

    private func arrived(_ message: Message, for reply: PendingReply, _ changes: PostChanges?) {
        if reply.isAnonymous { ownGuestReplies.insert(message.id) }
        // The stored reply first: the row must not disappear for a moment.
        changes?.post(.arrived(message))
        if message.parentMessageId == nil || message.parentMessageId == posts[reply.postID]?.id {
            changes?.post(.replied(postID: reply.postID, by: 1))
        }
        cancel(reply)
    }

    private func update(_ reply: PendingReply, _ change: (inout PendingReply) -> Void) {
        guard let index = pending[reply.postID]?.firstIndex(where: { $0.id == reply.id }) else { return }
        change(&pending[reply.postID]![index])
    }
}
