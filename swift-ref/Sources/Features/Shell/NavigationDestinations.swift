import SwiftUI

extension View {
    /// Registers the app's `Route` destinations on a navigation stack. Apply
    /// once at each stack's root content (not on pushed children, to avoid
    /// duplicate-destination warnings).
    func onvoDestinations() -> some View {
        navigationDestination(for: Route.self) { route in
            switch route {
            case .thread(let postId, let messageId): ThreadDetailView(postId: postId, focusMessageId: messageId)
            case .profile(let username): ProfileView(idOrUsername: username)
            case .category(let slug): CategoryFeedView(slug: slug)
            case .question(let id): InboxView(focusMessageId: id).id(id)
            case .messages: DMConversationsView()
            case .dm(let userId, let username): DMThreadView(userId: userId, username: username)
            case .bookmarks: BookmarksView()
            }
        }
    }
}
