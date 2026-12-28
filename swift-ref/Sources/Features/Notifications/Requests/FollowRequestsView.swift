import SwiftUI

/// Everybody who asks to follow.
struct FollowRequestsView: View {
    @Environment(AppModel.self) private var model
    @State private var requests: FollowRequestsModel?

    var body: some View {
        Group {
            if let requests { FollowRequestList(requests: requests) } else { OnvoColor.canvas }
        }
        .navigationTitle(tr("privacy.requests"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            let current = requests ?? FollowRequestsModel(api: model.api)
            requests = current
            await current.list.load()
        }
    }
}

private struct FollowRequestList: View {
    let requests: FollowRequestsModel
    @Environment(LiveUpdates.self) private var live

    private var list: PagedList<Author> { requests.list }

    var body: some View {
        ScrollView {
            VStack(spacing: OnvoSpacing.md) {
                OfflineBanner()
                content
            }
            .padding(.vertical, OnvoSpacing.md)
            .readableWidth()
        }
        .background(OnvoColor.canvas)
        .refreshes { await list.refresh() }
        .task { for await _ in live.changes(of: .followRequests) { await list.refresh() } }
    }

    @ViewBuilder
    private var content: some View {
        switch list.phase {
        case .idle, .loading:
            SkeletonList(6) { SkeletonRow(avatar: 42) }.padding(.top, OnvoSpacing.sm)
        case .failed(let error):
            ErrorState(error) { Task { await list.load() } }
        case .loaded where list.items.isEmpty && !list.hasMore:
            EmptyState(art: .people, title: tr("alerts.requests.empty"))
        case .loaded:
            LazyVStack(spacing: 0) {
                ForEach(list.items) { person in
                    FollowRequestRow(person: person, requests: requests)
                        .padding(.horizontal, OnvoSpacing.lg)
                        .overlay(alignment: .bottom) {
                            if person.id != list.items.last?.id { Hairline().padding(.leading, 70) }
                        }
                        .onAppear { list.loadMore(after: person) }
                }
            }
            .padding(.vertical, list.items.isEmpty ? 0 : 6)
            .cardSurface()
            .padding(.horizontal, OnvoSpacing.page)
            .onvoAnimation(value: list.items.map(\.id))
            ending
        }
    }

    @ViewBuilder
    private var ending: some View {
        if list.moreError != nil {
            OnvoButton(tr("privacy.retry"), icon: .refresh, kind: .secondary, size: .small) { Task { await list.loadMore() } }
        } else if list.hasMore {
            OnvoButton(tr("privacy.more"), kind: .secondary, size: .small, isLoading: list.isLoadingMore) {
                Task { await list.loadMore() }
            }
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack { FollowRequestsView().onvoDestinations() }.previewsApp()
}
#endif
