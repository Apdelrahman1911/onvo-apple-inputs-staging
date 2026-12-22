import Foundation

/// The Q→A→replies card model (`models.ts`). Assembled in Swift from `Message`
/// values (the wire returns messages; the web does the same via adapters).
/// `question` is nil for author-originated posts; `author` is the answerer.
struct Thread: Identifiable, Sendable, Equatable {
    let postId: String
    let author: Author
    let question: Message?
    var answer: Message         // var: optimistic engagement updates in place
    var replies: [Message]
    let createdAt: String
    let repostedBy: Author?
    let category: Category?

    // Bookmarks can include several individual comments in the same post.
    var id: String { answer.isRoot == false ? "message-\(answer.id)" : postId }

    init(postId: String, author: Author, question: Message?, answer: Message,
         replies: [Message] = [], createdAt: String, repostedBy: Author? = nil, category: Category? = nil) {
        self.postId = postId
        self.author = author
        self.question = question
        self.answer = answer
        self.replies = replies
        self.createdAt = createdAt
        self.repostedBy = repostedBy
        self.category = category
    }
}

extension Thread {
    /// Keep a reply that finished sending while the full thread was loading.
    /// The API counts direct children on each parent separately.
    mutating func insertReply(_ message: Message) {
        guard message.postId == postId, message.id != answer.id, message.id != question?.id,
              !replies.contains(where: { $0.id == message.id }) else { return }
        if message.parentMessageId == answer.id {
            answer.counts.replies += 1
        } else if let i = replies.firstIndex(where: { $0.id == message.parentMessageId }) {
            replies[i].counts.replies += 1
        }
        replies.append(message)
    }

    /// Traverse iteratively so a deep conversation cannot exhaust the stack.
    /// Promote orphaned branches only to the comment level, never to the post.
    func orderedReplies() -> [(message: Message, depth: Int)] {
        let replyIds = Set(replies.map(\.id))
        var children: [String: [Message]] = [:]
        for reply in replies {
            let parent = reply.parentMessageId.flatMap { replyIds.contains($0) ? $0 : nil } ?? answer.id
            children[parent, default: []].append(reply)
        }
        var seen = Set<String>()
        var ordered: [(Message, Int)] = []
        func visit(_ start: Message) {
            var stack = [(start, 0)]
            while let (reply, depth) = stack.popLast() {
                guard seen.insert(reply.id).inserted else { continue }
                ordered.append((reply, depth))
                for child in (children[reply.id] ?? []).reversed() {
                    stack.append((child, min(2, depth + 1)))
                }
            }
        }
        for top in children[answer.id] ?? [] { visit(top) }
        for leftover in replies where !seen.contains(leftover.id) { visit(leftover) }
        return ordered
    }
}

// MARK: - Adapters (port of lib/api/adapters.ts)

enum ThreadAdapter {
    /// A feed/list answer `Message` → a `Thread` card (replies fetched lazily).
    static func thread(from answer: Message) -> Thread {
        Thread(
            postId: answer.postId ?? answer.id,
            author: answer.author ?? .guest,
            question: questionMessage(from: answer),
            answer: answer,
            replies: [],
            createdAt: answer.createdAt,
            repostedBy: answer.repostedBy,
            category: answer.category.flatMap(Category.init(rawValue:))
        )
    }

    /// One stable SwiftUI identity per post, including within a single page.
    static func cards(from messages: [Message]) -> [Thread] {
        var seen = Set<String>()
        return messages.compactMap { row in
            guard row.isRoot != false, let postId = row.postId, !postId.isEmpty,
                  seen.insert(postId).inserted else { return nil }
            return thread(from: row)
        }
    }

    /// The API marks one published message. Both inbox questions and ordinary
    /// comments may also carry isReply, so that flag cannot identify the post.
    static func thread(from messages: [Message], knownAnswerId: String? = nil) -> Thread? {
        let answer: Message
        if let root = messages.first(where: { $0.isRoot == true }) {
            answer = root
        } else {
            guard messages.allSatisfy({ $0.isRoot == nil }) else { return nil }
            // Old responses: prefer the known feed card. A standalone post with
            // children is still a post. Only an anonymous parent is unambiguous.
            if let knownAnswerId, let known = messages.first(where: { $0.id == knownAnswerId }) {
                answer = known
            } else if let ask = messages.first(where: { $0.isAnonymous && $0.parentMessageId == nil }),
                      let published = messages.first(where: { $0.parentMessageId == ask.id && !$0.isAnonymous }) {
                answer = published
            } else if let original = messages.first(where: { $0.parentMessageId == nil && !$0.isAnonymous }) {
                answer = original
            } else { return nil }
        }
        let question = messages.first { $0.id == answer.parentMessageId && $0.parentMessageId == nil &&
            $0.postId == answer.postId && $0.id != answer.id } ?? questionMessage(from: answer)
        var seen: Set<String> = [answer.id]
        if let question { seen.insert(question.id) }
        let replies = messages.filter { $0.postId == answer.postId && seen.insert($0.id).inserted }
        return Thread(postId: answer.postId ?? answer.id, author: answer.author ?? .guest,
                      question: question, answer: answer, replies: replies, createdAt: answer.createdAt,
                      repostedBy: answer.repostedBy, category: answer.category.flatMap(Category.init(rawValue:)))
    }

    /// Build a synthetic `Message` from an answer's embedded question, so the
    /// question row (anon or not) can render above the answer with the sender
    /// the API declared. `author` comes straight from the DTO — never fabricated
    /// client-side.
    static func questionMessage(from answer: Message) -> Message? {
        guard let q = answer.question else { return nil }
        return Message(
            id: q.id,
            postId: answer.postId,
            body: q.body,
            mediaType: q.mediaType,
            mediaUrl: q.mediaUrl,
            media: q.media,
            isAnonymous: q.isAnonymous,
            isSeen: true,
            senderVuse: q.senderVuse ?? "anon",
            author: q.author,
            createdAt: q.createdAt
        )
    }
}
