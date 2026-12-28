import SwiftUI

/// The navigation stack of one tab, with every destination of the app and the
/// namespace that lets covers grow into the page they open.
struct TabStack<Root: View>: View {
    @Bindable var stack: AppRouter.Stack
    @ViewBuilder var root: () -> Root
    @Namespace private var covers

    var body: some View {
        NavigationStack(path: $stack.path) {
            root().onvoDestinations()
        }
        .environment(\.coverNamespace, covers)
        .nowPlayingInset()
    }
}

extension View {
    /// Registers all routes. Use it once per navigation stack, on its root.
    func onvoDestinations() -> some View {
        navigationDestination(for: Route.self) { RouteView(route: $0) }
    }
}

/// The one place that knows which screen belongs to a route.
struct RouteView: View {
    let route: Route

    var body: some View {
        switch route {
        case .thread(let post, let message): ThreadDetailView(postId: post, focusMessageId: message)
        case .profile(let target): ProfileView(target: target)
        case .people(let list): PeopleListView(list: list)
        case .category(let slug): CategoryFeedView(slug: slug)
        case .search: SearchView()
        case .bookmarks: BookmarksView()
        case .notifications: NotificationsView()
        case .followRequests: FollowRequestsView()

        case .game(let target): GamePageView(target: target).coverDestination(target.source)
        case .gameReplies(let target): GameRepliesView(target: target)
        case .genre(let category): GenreView(category: category)
        case .rooms(let game): RoomsView(game: game)
        case .library(let shelf): LibraryView(shelf: shelf)

        case .direct(let peer): DirectChatView(peer: peer).id(peer)
        case .group(let id): GroupChatView(id: id).id(id)
        case .groupInfo(let id): GroupInfoView(id: id)
        case .question(let id): QuestionView(messageId: id).id(id)
        case .inboxShelf(let shelf): InboxFolderView(folder: shelf)

        case .projects: ProjectsView()
        case .analytics: StudioAnalyticsView()
        case .buildChats: BuildSessionsView()
        case .buildChat(let id): BuildChatView(id: id).id(id)
        case .project(let target): ProjectView(target: target).id(target.id)
        case .settings(let section): SettingsView(section: section)
        }
    }
}

// MARK: - Covers that grow into pages

private struct CoverNamespaceKey: EnvironmentKey {
    static let defaultValue: Namespace.ID? = nil
}

extension EnvironmentValues {
    var coverNamespace: Namespace.ID? {
        get { self[CoverNamespaceKey.self] }
        set { self[CoverNamespaceKey.self] = newValue }
    }
}

extension View {
    /// Marks a cover as the start of the zoom. Use the `source` of the `GameTarget` it opens.
    func coverSource(_ id: String?, radius: CGFloat = OnvoRadius.xl) -> some View {
        modifier(CoverSource(id: id, radius: radius))
    }

    /// The other end of that zoom, on the page.
    func coverDestination(_ id: String?) -> some View {
        modifier(CoverDestination(id: id))
    }
}

private struct CoverSource: ViewModifier {
    let id: String?
    let radius: CGFloat
    @Environment(\.coverNamespace) private var namespace

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *), let id, let namespace {
            content.matchedTransitionSource(id: id, in: namespace) { $0.clipShape(RoundedRectangle.onvo(radius)) }
        } else {
            content
        }
    }
}

private struct CoverDestination: ViewModifier {
    let id: String?
    @Environment(\.coverNamespace) private var namespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *), let id, let namespace, !reduceMotion {
            content.navigationTransition(.zoom(sourceID: id, in: namespace))
        } else {
            content
        }
    }
}
