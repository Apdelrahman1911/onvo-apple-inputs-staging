import SwiftUI

/// The rows of a list of posts with every state it can be in. It stands inside the scroll view
/// of a page, for example below the header of a profile.
///
///     ScrollView {
///         ProfileHeader(…)
///         PostList(model: posts) { EmptyState(art: .timeline, title: …) }
///     }
///     .refreshes { await posts.refresh() }
struct PostList<Empty: View>: View {
    private let model: PostListModel
    private let empty: Empty
    @Environment(AppModel.self) private var app
    @Environment(EngagementStore.self) private var engagement
    @Environment(\.postChanges) private var changes

    init(model: PostListModel, @ViewBuilder empty: () -> Empty) {
        self.model = model
        self.empty = empty()
    }

    var body: some View {
        LazyVStack(spacing: PostCard.margin) {
            if model.list.items.isEmpty {
                PostListPlaceholder(list: model.list, empty: empty) { Task { await model.load() } }
            } else {
                ForEach(model.list.items) { post in
                    PostCard(post: post, context: model.context)
                        .onAppear { model.list.loadMore(after: post) }
                        .prefetchImages(model.list.photos(after: post), size: CGSize(width: 360, height: 270))
                }
                PostListEnd(list: model.list)
            }
        }
        .padding(.horizontal, PostCard.margin)
        .postDesk()
        .task(id: [ObjectIdentifier(model), ObjectIdentifier(engagement)]) {
            model.connect(api: app.api, engagement: engagement, changes: changes)
            await model.load()
        }
        .toastsRefreshFailure(of: model.list)
    }
}

extension PostList where Empty == EmptyState<EmptyView> {
    init(model: PostListModel) {
        self.init(model: model) { EmptyState(art: .timeline, title: tr("discover.empty")) }
    }
}

/// What stands in the place of the posts while there are none.
struct PostListPlaceholder<Empty: View>: View {
    let list: PagedList<Message>
    let empty: Empty
    let retry: () -> Void

    var body: some View {
        switch list.phase {
        case .idle, .loading:
            PostSkeletons()
        case .failed(let error):
            PostListFailure(error: error, retry: retry)
        case .loaded:
            empty.padding(.vertical, OnvoSpacing.xl)
        }
    }
}

/// Four cards in the shape of what is coming.
struct PostSkeletons: View {
    var body: some View {
        VStack(spacing: OnvoSpacing.feed) {
            card(showsMedia: false)
            card(showsMedia: true)
            card(showsMedia: false)
            card(showsMedia: false)
        }
    }

    private func card(showsMedia: Bool) -> some View {
        SkeletonPost(showsMedia: showsMedia).skeleton().padding(PostCard.inset).cardSurface()
    }
}

/// The page could not be loaded and there is nothing saved.
private struct PostListFailure: View {
    let error: APIError
    let retry: () -> Void

    var body: some View {
        let isOffline = !NetworkStatus.shared.isOnline
        EmptyState(art: isOffline ? .offline : .broken,
                   title: tr(isOffline ? "feed.home.offlineEmpty.title" : "timeline.errorTitle"),
                   message: tr(isOffline ? "feed.home.offlineEmpty.text"
                               : error.httpStatus == 429 ? "toast.rateLimited" : "timeline.errorHint")) {
            OnvoButton(tr("timeline.retry"), icon: .refresh, kind: .secondary, action: retry)
        }
        .padding(.vertical, OnvoSpacing.xl)
        // Nobody should have to tap once the phone is back in the net.
        .onChange(of: isOffline) { if !isOffline { retry() } }
    }
}

/// The last row: more is coming, more failed, or this was everything.
struct PostListEnd: View {
    let list: PagedList<Message>

    var body: some View {
        Group {
            if list.moreError != nil {
                HStack(spacing: OnvoSpacing.md) {
                    Text(tr("timeline.loadError")).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
                    OnvoButton(tr("timeline.retry"), kind: .secondary, size: .small) { Task { await list.loadMore() } }
                }
            } else if list.hasMore {
                ProgressView().tint(OnvoColor.textTertiary).accessibilityLabel(tr("common.loading"))
            } else if list.items.count > 3 {
                Text(tr("timeline.caughtUp")).onvoFont(.meta).foregroundStyle(OnvoColor.textTertiary)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, minHeight: 64)
        .padding(.bottom, OnvoSpacing.md)
    }
}

extension View {
    /// The rows stay when a refresh fails, so somebody has to say it. Offline there is a line
    /// on the page already.
    func toastsRefreshFailure(of list: PagedList<Message>) -> some View {
        onChange(of: list.refreshError?.httpStatus) { _, status in
            if status != nil, NetworkStatus.shared.isOnline, let error = list.refreshError { PostFailure.show(error) }
        }
    }
}

extension PagedList where Item == Message {
    /// The photos of the next cards. A photo that is there before its card has its shape at once.
    func photos(after post: Message) -> [String?] {
        guard let index = items.firstIndex(where: { $0.id == post.id }) else { return [] }
        return items[(index + 1)...].prefix(3).filter { $0.attachment == nil }.map(\.mediaUrl)
    }
}
