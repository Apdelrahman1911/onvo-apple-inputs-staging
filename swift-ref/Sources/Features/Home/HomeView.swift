import SwiftUI

/// The first tab: what people post and play, and the place to share something yourself.
struct HomeView: View {
    @Environment(EngagementStore.self) private var engagement

    /// A guest who signs in stays in the same shell but gets another Home.
    var body: some View { HomePage().id(ObjectIdentifier(engagement)) }
}

private struct HomePage: View {
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    @Environment(PlayCenter.self) private var play
    @Environment(EngagementStore.self) private var engagement
    @Environment(\.postChanges) private var changes
    @Environment(\.scenePhase) private var phase
    @State private var model = HomeModel()
    @State private var desk = PostDesk()
    /// The other feeds are built when they are opened for the first time, and then stay.
    @State private var opened: Set<AppLink.HomeFeed> = [.forYou]
    /// Rooms and people stand beside the posts instead of between them.
    @State private var hasSide = false
    @State private var showsAllPeople = false
    private let isPad = UIDevice.current.userInterfaceIdiom == .pad

    var body: some View {
        page
            .background(OnvoColor.canvas.ignoresSafeArea())
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { HomeToolbar(isMember: app.isMember) }
            .postDesk(desk)
            .onAppear {
                model.connect(api: app.api, engagement: engagement, changes: changes)
                follow(router.homeFeed)
            }
            .onChange(of: router.homeFeed) { _, feed in follow(feed) }
            .onChange(of: isWatched, initial: true) { watch() }
            .onChange(of: phase) { _, phase in
                switch phase {
                case .background: model.appLeft()
                case .active: Task { await model.appCameBack(to: router.homeFeed) }
                default: break
                }
            }
            .onChange(of: app.relationshipRevision) {
                Task { await model.relationshipsChanged(current: router.homeFeed) }
            }
    }

    @ViewBuilder
    private var page: some View {
        if app.isMember {
            Group {
                if isPad {
                    HStack(spacing: 0) {
                        feeds
                        if hasSide { HomeSide(model: model) { showsAllPeople = true }.frame(width: HomeSide.width) }
                    }
                    .onGeometryChange(for: Bool.self) { $0.size.width >= HomeSide.minimumPage } action: { hasSide = $0 }
                    .sheet(isPresented: $showsAllPeople) {
                        if let suggested = model.suggested { SuggestedPeopleSheet(suggested: suggested) }
                    }
                } else {
                    feeds
                }
            }
            .background { newPostShortcut }
        } else {
            GuestFeedView(model: model)
        }
    }

    /// The lists stay, so each keeps its rows and its place.
    private var feeds: some View {
        ZStack {
            ForEach(AppLink.HomeFeed.allCases.filter(opened.contains), id: \.self) { feed in
                HomeFeedView(model: model, feed: feed, isShown: router.homeFeed == feed, hasSide: hasSide)
            }
        }
    }

    /// Command-N, for a keyboard on the iPad.
    private var newPostShortcut: some View {
        Button(tr("shell.compose")) { router.present(.compose(ComposeDraft())) }
            .keyboardShortcut("n")
            .opacity(0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func follow(_ feed: AppLink.HomeFeed) {
        opened.insert(feed)
        watch()
    }

    /// Whether the feed is what this person sees: no other tab, page, sheet, story or game.
    private var isWatched: Bool {
        phase == .active && router.tab == .home && router.stacks[.home]!.path.isEmpty && router.sheet == nil
            && router.story == nil && desk.sheet == nil && play.stage != .fullScreen
    }

    private func watch() {
        for (feed, visits) in model.visits {
            let isRead = isWatched && feed == router.homeFeed
            if isRead { visits.keep(Set(model.list(feed).list.items.map(\.id))) }
            visits.isWatched = isRead
        }
    }
}

/// Search, the name, and the bell.
private struct HomeToolbar: ToolbarContent {
    let isMember: Bool
    @Environment(AppRouter.self) private var router

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button { router.open(.search) } label: { Image(onvo: .search) }
                .tint(OnvoColor.text)
                .accessibilityLabel(tr("search.title"))
        }
        ToolbarItem(placement: .principal) {
            if isMember { HomeFeedMenu() } else { Wordmark().accessibilityLabel(OnvoConfig.Brand.appName) }
        }
        ToolbarItem(placement: .topBarTrailing) {
            NotificationsBell { count in
                Image(onvo: .bell)
                    .overlay(alignment: .topTrailing) { CountBadge(count).padding(.top, -7).padding(.trailing, -9) }
            }
            .tint(OnvoColor.text)
        }
    }
}

private struct Wordmark: View {
    var body: some View {
        Image("OnvoWordmark")
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(height: 42)
            .foregroundStyle(OnvoColor.text)
    }
}

/// The name opens the choice of the feed, so the choice takes no room from the posts, and nothing
/// stands beside it. The other feeds show their own name instead, because they are the exception.
private struct HomeFeedMenu: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        @Bindable var router = router
        Menu {
            Picker(tr("feed.home.switch"), selection: $router.homeFeed) {
                ForEach(AppLink.HomeFeed.allCases, id: \.self) { feed in Label(feed.title, onvo: feed.icon).tag(feed) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            Group {
                if router.homeFeed == .forYou {
                    Wordmark()
                } else {
                    Text(verbatim: router.homeFeed.title).onvoFont(.title2).lineLimit(1)
                }
            }
            .foregroundStyle(OnvoColor.text)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .frame(minWidth: 96, minHeight: OnvoSize.touch)
            .contentShape(Rectangle())
        }
        .tint(OnvoColor.text)
        .accessibilityLabel(tr("feed.home.switch"))
        .accessibilityValue(router.homeFeed.title)
    }
}

private extension AppLink.HomeFeed {
    @MainActor var title: String {
        switch self {
        case .forYou: tr("feed.home.forYou")
        case .games: tr("feed.home.games")
        case .following: tr("feed.home.following")
        }
    }

    var icon: OnvoIcon {
        switch self {
        case .forYou: .sparkles
        case .games: .games
        case .following: .people
        }
    }
}

#if DEBUG
#Preview("Home") {
    NavigationStack { HomeView() }.previewsPosts()
}
#endif
