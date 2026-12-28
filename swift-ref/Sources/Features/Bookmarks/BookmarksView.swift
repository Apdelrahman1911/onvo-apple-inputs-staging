import SwiftUI

/// Saved posts and replies, the newest first. A bookmark that is taken off here keeps its row
/// until the next visit, so that a slip of the finger can be undone.
struct BookmarksView: View {
    @State private var posts = PostListModel(.bookmarks) { $0.posts.bookmarksSource() }
    @Environment(AppRouter.self) private var router
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            if model.isMember {
                PostList(model: posts) {
                    EmptyState(art: .bookmarks, title: tr("feed.empty.saved.title"), message: tr("feed.empty.saved.text")) {
                        OnvoButton(tr("feed.empty.saved.action"), kind: .secondary) { router.open(nil, in: .home) }
                    }
                }
                .padding(.vertical, OnvoSpacing.sm)
                .readableWidth()
            } else {
                EmptyState(art: .bookmarks, title: tr("feed.empty.saved.title"), message: tr("feed.empty.saved.text")) {
                    OnvoButton(tr("shell.guest.signIn")) { router.present(.signIn(.bookmarks)) }
                }
            }
        }
        .refreshes { await posts.refresh() }
        .background(OnvoColor.canvas.ignoresSafeArea())
        .navigationTitle(tr("bookmarks.title"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

#if DEBUG
#Preview("Bookmarks") {
    let model = AppModel()
    NavigationStack { BookmarksView() }
        .environment(model).environment(model.router).session(model.session)
}
#endif
