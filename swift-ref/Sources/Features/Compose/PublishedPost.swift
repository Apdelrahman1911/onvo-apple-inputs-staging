import Foundation

extension PostChanges {
    /// Hands an own new post to the lists as the server stored it. When that fails it comes with
    /// the next refresh. Instead of `.created`, which makes Home ask for the same post.
    func announce(_ post: String, api: OnvoAPI) {
        Task {
            let page = try? await api.posts.threadPage(postId: post)
            if let stored = page?.items.first(where: { $0.postId == post && !$0.isComment }) { self.post(.arrived(stored)) }
        }
    }
}
