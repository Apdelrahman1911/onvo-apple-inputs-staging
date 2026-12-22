import SwiftUI

/// Saved answers. Reached from the home header's bookmark button (bookmarks no
/// longer live inside the Inbox tabs).
struct BookmarksView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let api = model.api
        return ThreadFeedView(title: tr("bookmarks.title"), emptyMessage: tr("bookmarks.empty"), showsTitle: true) { cursor in
            try await api.posts.bookmarks(cursor: cursor)
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}
