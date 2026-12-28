import Foundation

/// Tells every open list about a post that was written, edited, hidden or deleted.
///
/// Whoever sends the request posts the change after the server confirmed it. Lists listen for
/// as long as they exist, also while another screen covers them.
@MainActor
final class PostChanges {
    enum Change: Equatable, Sendable {
        /// Written by a screen that knows only the ID. Home loads it and posts `arrived`.
        case created(postID: String)
        case edited(messageID: String, text: String)
        /// Deleted, or no longer open to this person.
        case removed(postID: String)
        case removedReply(messageID: String, postID: String)
        /// "Hide this post", and taking it back. The profile, the bookmarks and the thread keep it.
        case hidden(postID: String)
        case shown(postID: String)
        /// Blocked: nothing of this person may stay on screen.
        case removedAuthor(userID: String)
        /// The number of direct replies of a post changed.
        case replied(postID: String, by: Int)
        /// A new post or reply as the server stored it.
        case arrived(Message)
        /// The server knows something about this thread that the app does not.
        case threadChanged(postID: String)
    }

    private var listeners: [UUID: AsyncStream<Change>.Continuation] = [:]

    func post(_ change: Change) { listeners.values.forEach { $0.yield(change) } }

    /// The server no longer finds this message.
    func postGone(_ message: Message) {
        guard let postID = message.postId else { return }
        post(message.isRoot == false ? .removedReply(messageID: message.id, postID: postID) : .removed(postID: postID))
    }

    /// Ends with the task that listens.
    func updates() -> AsyncStream<Change> {
        let id = UUID()
        let (stream, continuation) = AsyncStream<Change>.makeStream()
        listeners[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { @MainActor in self?.listeners[id] = nil }
        }
        return stream
    }
}
