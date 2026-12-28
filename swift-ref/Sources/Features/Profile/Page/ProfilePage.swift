import SwiftUI

/// The profile itself: art, person, buttons, then the lists under a tab bar that
/// stays below the toolbar.
struct ProfilePage: View {
    let isRoot: Bool
    @State private var model: ProfileModel
    @State private var tab: ProfileTab
    @State private var isCollapsed = false
    /// The tabs have reached the toolbar and left the header behind.
    @State private var arePinned = false
    /// The room they play in has scrolled away.
    @State private var isRoomGone = false
    @State private var sheet: ProfileSheet?
    @State private var blocking: Author?
    @State private var showsSimilar = false
    @State private var hasSuggested = false
    @State private var viewer: MediaViewerRequest?
    @State private var startedStory = false

    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    @Environment(Relationships.self) private var people
    @Environment(GameChoices.self) private var choices
    @Environment(StoryTray.self) private var tray
    @Environment(RoomBoard.self) private var board
    /// Without transparency there are no blurred colors.
    @Environment(\.accessibilityReduceTransparency) private var isPlain

    init(target: ProfileTarget, api: OnvoAPI, isRoot: Bool) {
        self.isRoot = isRoot
        _model = State(initialValue: ProfileModel(target: target, api: api))
        _tab = State(initialValue: ProfileTab(target.section))
    }

    private var viewerID: String? { app.status?.user.id }

    /// Whose room the bar offers. Without a room there must be no item at all, or the bar draws
    /// an empty one. The own room is in the bar of the player already.
    private var playing: String? {
        guard let profile, !profile.isSelf, profile.access == .open, !profile.isPrivate else { return nil }
        return board.presence[profile.username] == nil ? nil : profile.username
    }

    /// The loaded profile with what was tapped here since.
    private var profile: Profile? { model.profile(with: people) }

    var body: some View {
        GeometryReader { proxy in
            page(width: proxy.size.width, topInset: proxy.safeAreaInsets.top)
        }
        .background(OnvoColor.canvas.ignoresSafeArea())
        .navigationTitle(isCollapsed ? profile?.author.name ?? "" : "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ProfileToolbar(isOwn: profile?.isSelf ?? isRoot, isRoot: isRoot,
                           playing: isCollapsed && isRoomGone ? playing : nil)
            if let profile, !profile.isSelf, profile.status == .active {
                ToolbarItem(placement: .topBarTrailing) { menu(profile) }
            }
        }
        .task {
            await model.load(viewer: viewerID, people: people)
            startStory()
            await startAsking()
            if app.isMember, let profile, !profile.isSelf, profile.access == .open { await model.loadSuggested() }
        }
        .onChange(of: people.ownProfileRevision) { if profile?.isSelf == true { reload() } }
        .onChange(of: profile?.access) { old, new in
            guard let old, let new, (old == .open) != (new == .open) else { return }
            Task {
                if new == .open {
                    await model.openContent(tab, viewer: viewerID, people: people)
                } else {
                    await model.closeContent(people: people)
                }
            }
        }
        .sheet(item: $sheet) { ProfileSheetContent(sheet: $0, ask: model.ask) { sheet = $0 } }
        .confirmsBlock($blocking)
        .mediaViewer($viewer)
    }

    // MARK: States

    @ViewBuilder
    private func page(width: CGFloat, topInset: CGFloat) -> some View {
        if case .failed(let error) = model.state {
            ProfileMissing(reason: .init(error), retry: reload)
        } else if let profile, profile.status != .active {
            ProfileMissing(reason: .closed(profile), retry: reload)
        } else {
            scroll(width: width, topInset: topInset).coordinateSpace(.named(ProfileSpace.page))
        }
    }

    private func scroll(width: CGFloat, topInset: CGFloat) -> some View {
        let games = ProfileGames(model.games.items, creator: profile?.username ?? "", pinned: choices.pinned)
        let tabs = ProfileTab.shown(isSelf: profile?.isSelf ?? false, games: games.shown.count)
        // A link can ask for a tab that this profile does not have.
        let open = tabs.contains(tab) ? tab : .posts
        return ScrollViewReader { reader in
            ScrollView {
                LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                    header(games: games, width: width, topInset: topInset).id("top")
                    if let profile {
                        if profile.access == .open {
                            Color.clear.frame(height: 0).id("tabs")
                            Section { list(open, profile, games) } header: { tabBar(tabs, open, isSheet: isCovered(games)) }
                        } else {
                            ProfileClosed(access: profile.access).padding(.top, OnvoSpacing.xl)
                        }
                    } else {
                        VStack(spacing: OnvoSpacing.xl) {
                            SkeletonPost()
                            SkeletonPost()
                        }
                        .skeleton()
                        .padding(OnvoSpacing.page)
                        .readableWidth()
                    }
                }
                .padding(.bottom, OnvoSpacing.xxl)
            }
            .keepsPlace(of: open, isCollapsed: isCollapsed) { reader.scrollTo("tabs", anchor: .top) }
            .scrollDismissesKeyboard(.interactively)
            .refreshes { await model.refresh(open, viewer: viewerID, people: people) }
            .onChange(of: router.stacks[.you]?.retaps) {
                guard isRoot else { return }
                withOnvoAnimation { reader.scrollTo("top", anchor: .top) }
                Task { await model.refresh(open, viewer: viewerID, people: people) }
            }
        }
    }

    // MARK: Header

    /// With art the page slides over the header. Without any it is a container that ends above the tabs.
    private func isCovered(_ games: ProfileGames) -> Bool {
        profile?.access == .open && band(games) != .none && !isPlain
    }

    private func band(_ games: ProfileGames) -> ProfileBand {
        profile.map { ProfileBand.resolve($0, games: games) } ?? .none
    }

    private func header(games: ProfileGames, width: CGFloat, topInset: CGFloat) -> some View {
        let person = profile?.author ?? model.target.author
        let band = band(games)
        let isCovered = isCovered(games)
        return VStack(spacing: 0) {
            VStack(spacing: 0) {
                identity(person, games)
                if let profile { details(profile) } else { ProfileSkeleton().padding(.top, OnvoSpacing.lg) }
            }
            .padding(.horizontal, OnvoSpacing.page)
            .readableWidth()
            // Above the face it would cover the art.
            if profile != nil { OfflineBanner(tr("profile.offline.saved")).padding(.top, OnvoSpacing.md).readableWidth() }
        }
        .padding(.bottom, isCovered ? OnvoSpacing.lg : 18)
        .frame(maxWidth: .infinity)
        .background {
            ProfileStage(band: band, width: width, topInset: topInset, isCovered: isCovered) { id in
                guard let game = games.shown.first(where: { $0.id == id }) else { return }
                router.open(.game(GameTarget(game, source: "profile/\(id)")))
            }
            .padding(.top, -topInset)
            .padding(.bottom, isCovered ? -PageEdge.radius : 0)
        }
        .environment(\.isOnGlow, band != .none && !isPlain)
        .onvoAnimation(value: band == .none)
    }

    @ViewBuilder
    private func identity(_ person: Author?, _ games: ProfileGames) -> some View {
        if let person {
            VStack(spacing: 10) {
                ProfileCounts(profile: profile) {
                    ProfileFace(person: person, isSmall: profile?.smallAvatar ?? false, story: ring,
                                onStory: openStory, onAdd: profile?.isSelf == true ? addStory : nil)
                }
                ProfileName(person: person, marks: person.badgeMarks,
                            country: OnvoCountry.byCode[profile?.country?.uppercased() ?? ""])
            }
            // Between the buttons of the toolbar there is room for the edge of the face.
            .padding(.top, -6)
            .onGeometryChange(for: Bool.self) { $0.frame(in: .named(ProfileSpace.page)).maxY < 0 } action: { hidden in
                withOnvoAnimation(OnvoMotion.fade) { isCollapsed = hidden }
            }
        } else {
            VStack(spacing: 10) {
                SkeletonCircle(size: 118)
                SkeletonLine(width: 170, height: 20)
                SkeletonLine(width: 96)
            }
            .skeleton()
        }
    }

    @ViewBuilder
    private func details(_ profile: Profile) -> some View {
        if let bio = profile.bio?.trimmingCharacters(in: .whitespacesAndNewlines), !bio.isEmpty {
            Text(verbatim: bio)
                .onvoFont(.callout)
                .foregroundStyle(OnvoColor.text)
                // All of it is in the About tab.
                .lineLimit(4)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.center)
                .autoDirection(bio)
                .frame(maxWidth: 420)
                .padding(.top, OnvoSpacing.sm)
                .textSelection(.enabled)
        }
        ProfileLinks(links: profile.links).padding(.top, OnvoSpacing.md)
        Group {
            if profile.isSelf {
                OwnProfileActions(onEdit: { sheet = .edit }, onShare: { share(profile) })
                OwnFollowRequests()
            } else {
                ProfileActions(profile: profile, onAsk: { sheet = .ask(profile.author) }, onFollowed: followed, onGone: reload)
            }
        }
        .padding(.top, OnvoSpacing.md)
    }

    /// For a link that leads to exactly this.
    private func startAsking() async {
        guard model.target.asks, !model.ask.hasOpened, let profile, !profile.isSelf, profile.status == .active,
              profile.access != .blocked else { return }
        // The page is still sliding in, and a sheet would cut that short.
        guard (try? await Task.sleep(for: .milliseconds(450))) != nil, sheet == nil else { return }
        model.ask.hasOpened = true
        sheet = .ask(profile.author)
    }

    /// The cover comes along, whether it is a photo or a game.
    private func share(_ profile: Profile) {
        let games = ProfileGames(model.games.items, creator: profile.username, pinned: choices.pinned)
        let cover: String? = switch band(games) {
        case .picture(let address), .game(_, _, let address): address
        case .none: nil
        }
        sheet = .share(.profile(profile.author, bio: profile.bio, cover: cover))
    }

    private func menu(_ profile: Profile) -> some View {
        ProfileMenu(profile: profile, suggested: model.suggested, hasStory: ring != nil,
                    onShare: { share(profile) },
                    onSuggested: { if let suggested = model.suggested { sheet = .suggested(suggested) } },
                    onAvatar: openAvatar, onBlock: { blocking = profile.author })
    }

    // MARK: Lists

    /// On the page itself, below the header. As a sheet it is the upper edge of the page, over the end of the art.
    private func tabBar(_ tabs: [ProfileTab], _ open: ProfileTab, isSheet: Bool) -> some View {
        let radius = isSheet && !arePinned ? PageEdge.radius : 0
        return PlainTabs(selection: Binding(get: { open }, set: { tab = $0 }),
                         choices: tabs.map { Choice($0, tr("profile.tabs.\($0.rawValue)")) },
                         arrangement: .equal)
            .readableWidth()
            .frame(maxWidth: .infinity)
            .padding(.top, 6)
            .background(OnvoColor.canvas, in: UnevenRoundedRectangle(topLeadingRadius: radius, topTrailingRadius: radius,
                                                                     style: .continuous))
            .onGeometryChange(for: Bool.self) { $0.frame(in: .named(ProfileSpace.page)).minY < 1 } action: { arePinned = $0 }
    }

    @ViewBuilder
    private func list(_ tab: ProfileTab, _ profile: Profile, _ games: ProfileGames) -> some View {
        if showsSimilar, let suggested = model.suggested {
            SuggestedRail(suggested: suggested) { sheet = .suggested(suggested) }
                .padding(.top, OnvoSpacing.lg)
                .transition(.opacity)
        }
        if !profile.isPrivate {
            // It takes no room while they play in none.
            PresenceCard(handle: profile.username)
                .padding(.horizontal, OnvoSpacing.feed)
                .padding(.top, board.presence[profile.username] == nil ? 0 : OnvoSpacing.feed)
                .readableWidth()
                // Below the tabs, which stay.
                .onGeometryChange(for: Bool.self) { $0.frame(in: .named(ProfileSpace.page)).maxY < 60 } action: { isRoomGone = $0 }
        }
        if profile.invitesToCrew, tab == .posts {
            CrewOffer(leader: profile.author) { reload() }
                .padding(.horizontal, OnvoSpacing.feed)
                .padding(.top, OnvoSpacing.feed)
                .readableWidth()
        }
        if tab == .games {
            ProfileGamesGrid(games: games, list: model.games, isSelf: profile.isSelf)
        } else if tab == .about {
            ProfileAbout(profile: profile, games: games, hasMoreGames: model.games.hasMore)
        } else if let feed = model.feed(tab) {
            if tab == .posts {
                Group {
                    if !games.pins.isEmpty {
                        PinnedGames(games: games.pins, isSelf: profile.isSelf) { withOnvoAnimation { self.tab = .games } }
                    } else if profile.isSelf, !feed.list.isEmpty {
                        // Without posts the empty state offers the same three things.
                        PromptRow().padding(.horizontal, OnvoSpacing.feed)
                    }
                }
                .padding(.top, OnvoSpacing.feed)
                .readableWidth()
            }
            PostList(model: feed) { ProfileEmpty(tab: tab, profile: profile) }
                .id(tab)
                .padding(.top, OnvoSpacing.feed)
                .readableWidth()
        }
    }

    // MARK: Actions

    private func reload() { Task { await model.load(viewer: viewerID, people: people) } }

    private func followed() {
        guard !hasSuggested, model.suggested != nil else { return }
        hasSuggested = true
        withOnvoAnimation { showsSimilar = true }
    }

    /// The tray knows which ones were watched. The profile only knows that there is one.
    private var stories: ProfileStories? {
        guard let profile, profile.access == .open else { return nil }
        return ProfileStories(of: profile.id, in: tray.stories.value ?? [], known: profile.storyId)
    }

    private var ring: StoryRing.State? { stories.map { $0.areSeen ? .seen : .unseen } }

    private func openStory() {
        guard let stories else { return }
        router.show(story: StoryTarget(id: stories.first, order: stories.order ?? [], owner: profile?.username))
    }

    private func startStory() {
        guard !startedStory, let story = model.target.story, profile?.access == .open else { return }
        startedStory = true
        router.show(story: StoryTarget(id: story, owner: profile?.username))
    }

    private func addStory() { router.present(.composeStory(StoryDraft())) }

    private func openAvatar() {
        guard let author = profile?.author, let address = author.avatarUrlLarge ?? author.avatarUrl else { return }
        viewer = MediaViewerRequest([MediaItem(address, label: author.name)])
    }
}
