import Foundation

/// Unfinished replies under posts and games. They are kept in memory only.
///
/// They outlive a login: a guest who signs in to send a reply goes on with it, and so does
/// somebody whose login the server ended. The app starts an empty one when an account signs out.
@MainActor
final class UnsentReplies {
    var games: [String: ReplyDraft] = [:]
    private var posts: [String: ThreadShelf.Draft] = [:]
    /// Sent replies that came back. Their thread is still on screen and saves its field once more
    /// while it closes, which must not replace them.
    private var returned: [String: ThreadShelf.Draft] = [:]

    /// Free of the main actor, so that it can be a default argument.
    nonisolated init() {}

    func draft(for post: String) -> ThreadShelf.Draft {
        returned[post] = nil
        return posts[post] ?? .init()
    }

    func keep(_ draft: ThreadShelf.Draft, for post: String) {
        var draft = draft
        if let earlier = returned.removeValue(forKey: post) {
            draft = Self.isEmpty(draft) ? earlier : .init(text: earlier.text + "\n" + draft.text, target: draft.target)
        }
        posts[post] = Self.isEmpty(draft) ? nil : draft
    }

    /// A reply that did not go out before the login ended.
    func putBack(_ text: String, for post: String) {
        let known = posts[post] ?? .init()
        let draft = ThreadShelf.Draft(text: Self.isEmpty(known) ? text : known.text + "\n" + text, target: known.target)
        (posts[post], returned[post]) = (draft, draft)
    }

    private static func isEmpty(_ draft: ThreadShelf.Draft) -> Bool { draft.text.allSatisfy(\.isWhitespace) }
}
