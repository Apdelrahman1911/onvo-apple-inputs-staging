import Foundation

/// Publishes something that the server can not recognize as a repetition.
///
/// A new post, a quote and a reply have no key that tells a second attempt from a second
/// post. When the answer gets lost, this looks for the post instead of sending it again.
struct CarefulPublish: Sendable {
    enum Outcome: Sendable {
        /// With the ID of the post.
        case published(String)
        /// The answer got lost and the post is not to be found. It may still exist.
        case unconfirmed
        case refused(APIError)
    }

    let send: @Sendable () async throws -> String
    /// The ID of the post if it arrived after all.
    let find: @Sendable () async throws -> String?
    /// Before the second look. The post may still be on its way into the lists.
    let pause: @Sendable () async -> Void

    init(send: @escaping @Sendable () async throws -> String, find: @escaping @Sendable () async throws -> String?,
         pause: @escaping @Sendable () async -> Void = { try? await Task.sleep(for: .seconds(2)) }) {
        self.send = send
        self.find = find
        self.pause = pause
    }

    func run() async -> Outcome {
        do {
            return .published(try await send())
        } catch let error as APIError where !Self.mayHaveArrived(error) {
            return .refused(error)
        } catch {
            if let post = try? await find() { return .published(post) }
            await pause()
            if let post = try? await find() { return .published(post) }
            return .unconfirmed
        }
    }

    /// The request left, but nobody knows what became of it.
    static func mayHaveArrived(_ error: APIError) -> Bool { error.httpStatus == 0 || error.httpStatus >= 500 }
}

/// What a post looks like that was just sent, to find it among the newest posts of its author.
struct SentPost: Sendable {
    let author: String
    let text: String
    let attachment: PostAttachment?
    /// The message it quotes.
    var quoting: String?
    let sentAt: Date

    /// Clocks of phones and servers are never quite the same.
    private static let tolerance: TimeInterval = 20

    /// The ID of the post.
    func find(in posts: [Message]) -> String? {
        posts.first(where: matches)?.postId
    }

    private func matches(_ post: Message) -> Bool {
        guard post.author?.id == author, post.repostedBy == nil, post.quoteMessageId == quoting, post.isRoot != false,
              (post.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines) == text,
              let createdAt = RelativeTime.date(from: post.createdAt),
              createdAt >= sentAt.addingTimeInterval(-Self.tolerance) else { return false }
        switch attachment {
        case nil: return post.attachment == nil && post.mediaUrl == nil
        case .photo: return post.attachment == nil && post.mediaUrl != nil
        case .game(let share): return post.game?.id == share.id && post.game?.kind == share.kind
        case .catalog(let item): return post.attachment?.id == item.id && post.attachment?.type == item.type
        }
    }
}
