import Foundation

/// The rows below a post: stored replies and those on their way, in reading order.
struct ReplyTree: Equatable {
    enum Content: Equatable {
        case reply(Message)
        case pending(PendingReply)
        /// Shows or hides the answers below a reply.
        case fold(reply: String, count: Int, isOpen: Bool)
    }

    struct Row: Identifiable, Equatable {
        let content: Content
        /// 0 for an answer to the post, 1 and 2 for answers below it.
        let depth: Int
        /// The username of the person it answers, when that is not the reply right above the branch.
        let mention: String?
        let id: String

        init(_ content: Content, depth: Int, mention: String? = nil) {
            self.content = content
            self.depth = depth
            self.mention = mention
            id = switch content {
            case .reply(let message): message.id
            case .pending(let reply): reply.id.uuidString
            case .fold(let reply, _, _): "fold-\(reply)"
            }
        }
    }

    private(set) var rows: [Row] = []
    /// Loaded replies that wait behind "Show more".
    private(set) var hidden = 0

    /// - Parameters:
    ///   - limit: how many answers to the post are shown, each with everything below it.
    ///   - wanted: replies that are shown wherever they are, together with their branch.
    ///   - folds: which branches the reader opened and closed. Nil shows everything, without a way to close it.
    init(_ thread: Thread, pending: [PendingReply] = [], limit: Int = .max, wanted: Set<String> = [], folds: Folds? = nil) {
        let drafts = Dictionary(grouping: pending, by: \.parentID)
        let names = Dictionary(thread.replies.map { ($0.id, $0.isGuestAuthor ? nil : $0.writer.username) }) { first, _ in first }
        var known: Set<String> = []
        var branches: [[Row]] = []
        for (message, depth) in thread.sortedReplies() {
            known.insert(message.id)
            if depth == 0 || branches.isEmpty { branches.append([]) }
            let parent = depth > 1 ? message.parentMessageId.flatMap { names[$0] ?? nil } : nil
            branches[branches.count - 1].append(Row(.reply(message), depth: depth, mention: parent))
            for reply in drafts[message.id] ?? [] {
                let parent = depth > 0 ? names[message.id] ?? nil : nil
                branches[branches.count - 1].append(Row(.pending(reply), depth: min(2, depth + 1), mention: parent))
            }
        }
        for (index, branch) in branches.enumerated() {
            let isWanted = branch.contains { row in
                if case .pending = row.content { return true }
                return wanted.contains(row.id)
            }
            if index < limit || isWanted { rows += folds?.fold(branch, wanted: wanted) ?? branch } else { hidden += branch.count }
        }
        // An answer to the post, or to a reply that is gone meanwhile, stands at the end.
        rows += pending.filter { !known.contains($0.parentID) }.map { Row(.pending($0), depth: 0) }
    }
}

extension ReplyTree {
    /// Answers to a reply wait behind one line until somebody asks for them.
    struct Folds: Equatable {
        private var opened: Set<String> = []
        private var closed: Set<String> = []

        mutating func toggle(_ reply: String, isOpen: Bool) {
            if isOpen { opened.remove(reply); closed.insert(reply) } else { closed.remove(reply); opened.insert(reply) }
        }

        /// Something new came in, and it has to be seen.
        mutating func forgetClosed() { closed = [] }

        fileprivate func fold(_ branch: [Row], wanted: Set<String>) -> [Row] {
            let answers = branch.dropFirst()
            let count = answers.count { if case .reply = $0.content { true } else { false } }
            guard let first = branch.first, count > 0 else { return branch }
            let isSending = answers.contains { if case .pending = $0.content { true } else { false } }
            let isOpen = isSending || opened.contains(first.id)
                || (!closed.contains(first.id) && answers.contains { wanted.contains($0.id) })
            let line = Row(.fold(reply: first.id, count: count, isOpen: isOpen), depth: 1)
            return isOpen ? branch + [line] : [first, line]
        }
    }
}

extension Thread {
    /// Oldest first on every level. `orderedReplies` keeps the order of the array it finds.
    func sortedReplies() -> [(message: Message, depth: Int)] {
        var sorted = self
        sorted.replies.sort {
            // Both dates have the same form, so their texts sort like the dates.
            ($0.createdAt, Int64($0.id) ?? .max) < ($1.createdAt, Int64($1.id) ?? .max)
        }
        return sorted.orderedReplies()
    }

    /// This thread after a change somewhere in the app. Nil when its post has to go.
    func after(_ change: PostChanges.Change) -> Thread? {
        guard let post = answer.after(change) else { return nil }
        var thread = self
        thread.answer = post
        // Answers to a removed reply move up to the first level by themselves.
        thread.replies = replies.compactMap { $0.after(change) }
        if case .removedReply(let id, _) = change, let parent = replies.first(where: { $0.id == id })?.parentMessageId,
           let index = thread.replies.firstIndex(where: { $0.id == parent }) {
            thread.replies[index].counts.replies = max(0, thread.replies[index].counts.replies - 1)
        }
        if case .arrived(let message) = change, message.postId == postId, message.isComment,
           !replies.contains(where: { $0.id == message.id }) {
            thread.replies.append(message)
            if let index = thread.replies.firstIndex(where: { $0.id == message.parentMessageId }) {
                thread.replies[index].counts.replies += 1
            }
        }
        return thread
    }
}

extension Thread {
    /// The newest first page over what is on screen. Replies of later pages stay. A reply that
    /// belongs on this page and is not there was deleted.
    /// - Parameter isWhole: there is no page after this one.
    func refreshed(with page: Thread, isWhole: Bool) -> Thread {
        var thread = page
        let end = page.replies.compactMap { Int64($0.id) }.max() ?? 0
        if !isWhole { thread.mergeReplyPage(replies.filter { (Int64($0.id) ?? .max) > end }) }
        return thread
    }
}
