import SwiftUI

/// One feed of Home with everything around it: stories and the prompt above, open rooms and people between the posts.
struct HomeFeedView: View {
    let model: HomeModel
    let feed: AppLink.HomeFeed
    let isShown: Bool
    /// Rooms and people are beside this list on a wide iPad.
    var hasSide = false

    @Environment(AppRouter.self) private var router
    @Environment(StoryTray.self) private var stories
    @Environment(RoomBoard.self) private var board
    @State private var showsCompose = false
    @State private var showsAllPeople = false
    /// A tap on the tab refreshes too, without the wheel that a pull brings along.
    @State private var isRenewing = false
    private let top = "top"

    var body: some View {
        let posts = model.list(feed)
        ScrollViewReader { scroll in
            ScrollView {
                VStack(spacing: OnvoSpacing.feed) {
                    if isRenewing {
                        ProgressView()
                            .tint(OnvoColor.textTertiary)
                            .frame(height: 32)
                            .accessibilityLabel(tr("common.loading"))
                            .transition(.opacity)
                    }
                    header
                    rows(posts)
                }
                .readableWidth()
                .onvoAnimation(value: isRenewing)
                .id(top)
            }
            .refreshes {
                async let people: Void = model.loadSuggestions()
                async let page: Void = model.refresh(feed)
                async let news: Void = stories.refresh(.changed)
                async let rooms: Void = board.popular.load()
                _ = await (people, page, news, rooms)
            }
            .overlay(alignment: .top) { newPosts(scroll) }
            .overlay(alignment: .bottomTrailing) { composeButton }
            .onChange(of: router.stacks[.home]!.retaps) {
                guard isShown else { return }
                if model.isAtTop[feed] ?? true {
                    Task {
                        isRenewing = true
                        await model.refresh(feed)
                        isRenewing = false
                    }
                } else {
                    withOnvoAnimation { scroll.scrollTo(top, anchor: .top) }
                }
            }
        }
        .opacity(isShown ? 1 : 0)
        .allowsHitTesting(isShown)
        .accessibilityHidden(!isShown)
        .onvoAnimation(OnvoMotion.fade, value: isShown)
        .task(id: isShown) { if isShown { await model.load(feed) } }
        .task { if model.suggested == nil { await model.loadSuggestions() } }
        // Known before anybody has scrolled that far.
        .task { if feed == .forYou, !hasSide { await board.popular.prepare() } }
        .toastsRefreshFailure(of: posts.list)
        .sheet(isPresented: $showsAllPeople) {
            if let suggested = model.suggested { SuggestedPeopleSheet(suggested: suggested) }
        }
    }

    // MARK: Above the posts

    private var header: some View {
        // Some of these stay in place without anything to show, and then must not cost a gap.
        ShelfStack(spacing: OnvoSpacing.md) {
            // Without saved posts the page below says it.
            if !model.list(feed).list.items.isEmpty { OfflineBanner(tr("feed.home.offline")) }
            StoriesRow()
            PromptRow()
                .padding(.horizontal, PostCard.margin)
                // The button below takes over when the row has left the screen.
                .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView(axis: .vertical)).maxY < 0 } action: {
                    showsCompose = $0
                }
        }
        .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView(axis: .vertical)).minY > -40 } action: {
            model.isAtTop[feed] = $0
        }
    }

    // MARK: Posts

    private func rows(_ posts: PostListModel) -> some View {
        LazyVStack(spacing: PostCard.margin) {
            if posts.list.items.isEmpty {
                PostListPlaceholder(list: posts.list, empty: empty) { Task { await model.load(feed) } }
                    .padding(.horizontal, OnvoSpacing.feed)
            } else {
                ForEach(posts.list.items) { post in
                    PostCard(post: post, context: posts.context)
                        .reportsVisits(of: post.id, to: model.visits[feed])
                        .padding(.horizontal, PostCard.margin)
                        .onAppear { posts.list.loadMore(after: post) }
                        .prefetchImages(posts.list.photos(after: post), size: CGSize(width: 360, height: 270))
                    if feed == .forYou {
                        if post.id == last(of: 2, posts.list.items) { rooms }
                        if post.id == last(of: 5, posts.list.items) { people }
                    }
                }
                PostListEnd(list: posts.list)
            }
        }
    }

    /// The post that something follows: the one with this number, or the last one of a short feed.
    private func last(of count: Int, _ posts: [Message]) -> String? { posts.prefix(count).last?.id }

    @ViewBuilder
    private var rooms: some View {
        if !hasSide { RoomRail(game: nil, margin: PostCard.margin, air: OnvoSpacing.lg, isInFeed: true) }
    }

    @ViewBuilder
    private var people: some View {
        if !hasSide, let suggested = model.suggested {
            SuggestedRail(suggested: suggested) { showsAllPeople = true }
                .padding(.vertical, OnvoSpacing.lg)
        }
    }

    @ViewBuilder
    private var empty: some View {
        if feed == .forYou {
            VStack(spacing: OnvoSpacing.xl) {
                FirstPostInvitation()
                rooms.padding(.horizontal, -OnvoSpacing.feed)
            }
        } else if feed == .games {
            EmptyState(art: .games, title: tr("feed.empty.games.title"), message: tr("feed.empty.games.text")) {
                OnvoButton(tr("feed.empty.games.action"), icon: .games) { router.select(.games) }
            }
        } else {
            VStack(spacing: OnvoSpacing.xl) {
                EmptyState(art: .people, title: tr("feed.empty.following.title"), message: tr("feed.empty.following.text")) {
                    VStack(spacing: OnvoSpacing.sm) {
                        OnvoButton(tr("people.find"), icon: .search) { router.open(.search) }
                        OnvoButton(tr("feed.home.forYou"), kind: .plain) { router.homeFeed = .forYou }
                    }
                }
                // The rail reaches the edges of the page.
                people.padding(.horizontal, -OnvoSpacing.feed)
            }
        }
    }

    // MARK: Floating

    @ViewBuilder
    private func newPosts(_ scroll: ScrollViewProxy) -> some View {
        ZStack {
            if model.newPosts.contains(feed) {
                OnvoButton(tr("feed.home.newPosts"), icon: .arrowUp, kind: .glassAction, size: .small) {
                    Task {
                        await model.showNewPosts(feed)
                        withOnvoAnimation { scroll.scrollTo(top, anchor: .top) }
                    }
                }
                .accessibilityHint(tr("feed.home.newPostsHint"))
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .padding(.top, OnvoSpacing.sm)
        .onvoAnimation(value: model.newPosts)
    }

    private var composeButton: some View {
        ZStack {
            if showsCompose {
                IconButton(.compose, label: tr("shell.compose"), surface: .glassAction, size: 56) {
                    router.present(.compose(ComposeDraft()))
                }
                .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .padding(OnvoSpacing.lg)
        .onvoAnimation(OnvoMotion.control, value: showsCompose)
    }
}

/// What somebody without an account sees: the newest public posts.
struct GuestFeedView: View {
    let model: HomeModel
    @Environment(AppRouter.self) private var router
    @State private var isAtTop = true

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(spacing: OnvoSpacing.md) {
                    // Always there, because it is the top that the page scrolls to.
                    VStack(spacing: 0) { OfflineBanner() }
                        .frame(maxWidth: .infinity)
                        .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView(axis: .vertical)).minY > -40 } action: {
                            isAtTop = $0
                        }
                        .id("top")
                    PostList(model: model.latest) { FirstPostInvitation() }
                }
                .readableWidth()
            }
            .refreshes { await model.latest.refresh() }
            .onChange(of: router.stacks[.home]!.retaps) {
                if isAtTop {
                    Task { await model.latest.refresh() }
                } else {
                    withOnvoAnimation { scroll.scrollTo("top", anchor: .top) }
                }
            }
        }
    }
}

private extension View {
    /// Building a row is not seeing it: lazy stacks build ahead. Only what is really on screen
    /// may count, because the server hides a seen post for days.
    func reportsVisits(of id: String, to visits: FeedVisits?) -> some View {
        onGeometryChange(for: Bool.self) { row in
            guard let screen = row.bounds(of: .scrollView(axis: .vertical)) else { return false }
            return FeedVisits.isSeen(top: -screen.minY, height: row.size.height, screen: screen.height)
        } action: { visits?.set(id, isVisible: $0) }
        .onDisappear { visits?.left(id) }
    }
}
