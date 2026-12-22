import Foundation

/// Typed navigation destinations pushed onto a tab's `NavigationStack`.
enum Route: Hashable {
    case thread(postId: String, messageId: String? = nil)
    case profile(username: String)
    case category(slug: String)
    case question(messageId: String)
    case messages
    case dm(userId: String, username: String)
    case bookmarks
}
