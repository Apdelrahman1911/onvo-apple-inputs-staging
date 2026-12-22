import SwiftUI
import Observation

/// Private conversations, ordered by most recent activity.
struct DMConversationsView: View {
    @Environment(AppModel.self) private var model
    @State private var conversations: [Conversation] = []
    @State private var cursor: String?
    @State private var hasMore = true
    @State private var loading = false
    @State private var loadedOnce = false
    @State private var failed = false

    var body: some View {
        List {
            ForEach(conversations) { convo in
                NavigationLink(value: Route.dm(userId: convo.peer.id, username: convo.peer.username)) {
                    row(convo)
                }
            }
            if let next = cursor, hasMore, !loading {
                ProgressView().task(id: next) { await loadMore() }
            } else if failed, !conversations.isEmpty {
                Button(tr("timeline.retry")) { Task { await loadMore(reset: cursor == nil) } }
            }
            if loading { ProgressView().frame(maxWidth: .infinity) }
        }
        .listStyle(.plain)
        .overlay {
            if conversations.isEmpty, loadedOnce, !loading {
                if failed {
                    ErrorStateView { Task { await loadMore(reset: true) } }
                } else {
                    EmptyStateView(art: .people, title: tr("dm.empty"))
                }
            }
        }
        .navigationTitle(tr("dm.title"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await loadMore(reset: true) }
        .refreshable { await loadMore(reset: true) }
    }

    private func row(_ convo: Conversation) -> some View {
        HStack(spacing: OnvoSpacing.md) {
            Avatar(url: convo.peer.avatarUrl, name: convo.peer.name, size: 48)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(convo.peer.name).font(.subheadline.weight(.semibold))
                    if convo.peer.isVerified { Image(systemName: "checkmark.seal.fill").font(.caption2).foregroundStyle(OnvoColor.verified) }
                    Spacer()
                    Text(RelativeTime.short(convo.lastMessage.createdAt)).font(.caption2).foregroundStyle(.secondary)
                }
                HStack {
                    Text(convo.lastMessage.body ?? tr("dm.attachment")).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    Spacer()
                    if convo.unread > 0 {
                        Text("\(convo.unread)").font(.caption2.weight(.bold)).foregroundStyle(.white)
                            .padding(.horizontal, 7).padding(.vertical, 2)
                            .background(OnvoColor.brand, in: Capsule())
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func loadMore(reset: Bool = false) async {
        guard (reset || hasMore || failed), !loading else { return }
        if reset { cursor = nil; hasMore = true; failed = false }
        loading = true; defer { loading = false; loadedOnce = true }
        do {
            let page = try await model.api.dms.list(cursor: cursor)
            if reset { conversations = page.items } else { conversations.appendDeduplicated(page.items) }
            hasMore = page.hasMore && page.nextCursor != nil && page.nextCursor != cursor
            cursor = page.nextCursor
            failed = false
        } catch {
            failed = true
            hasMore = false
        }
    }
}
