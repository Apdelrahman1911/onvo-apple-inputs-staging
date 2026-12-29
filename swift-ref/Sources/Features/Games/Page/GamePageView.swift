import SwiftUI

/// Everything about one game, and the way into it. Also the page behind a private link, which
/// has no ratings, replies or saves.
struct GamePageView: View {
    let target: GameTarget
    @Environment(AppModel.self) private var app

    var body: some View {
        GamePageScreen(target: target, model: GamePageModel(game: target.id, card: target.card, api: app.api))
    }
}

private struct GamePageScreen: View {
    let target: GameTarget
    @State private var model: GamePageModel
    @State private var prompts = ReplyPrompts()
    @State private var viewer: MediaViewerRequest?
    @State private var isBlocking = false
    @State private var isRefreshing = false
    @State private var isPlayGone = false
    @State private var isTitleGone = false
    /// The comment a notification was about. It lights up for a moment and then stays on the page.
    @State private var wanted: String?
    @State private var highlighted: String?
    @State private var hasArrived = false
    @State private var listing = PlayActivity.Listing()
    @FocusState private var isWriting: Bool
    @Namespace private var pictures

    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    @Environment(PlayCenter.self) private var play
    @Environment(GameChoices.self) private var choices
    @Environment(Relationships.self) private var people
    @Environment(RoomBoard.self) private var rooms
    @Environment(\.scenePhase) private var scenePhase
    private var taps = GameTaps()

    init(target: GameTarget, model: GamePageModel) {
        self.target = target
        _model = State(wrappedValue: model)
    }

    var body: some View {
        // Outside of the scroll view, because its content runs up behind the bars.
        GeometryReader { screen in
            ScrollViewReader { reader in
                ScrollView {
                    content(width: screen.size.width, topInset: screen.safeAreaInsets.top) { go(to: $0, reader) }
                }
                .ignoresSafeArea(.container, edges: .top)
                .scrollDismissesKeyboard(.interactively)
                .refreshes { await refresh() }
                .overlay(alignment: .top) {
                    // The page starts at the edge of the screen, where the bar covers the spinner of the system.
                    if isRefreshing {
                        ProgressView().tint(.white).padding(.top, OnvoSpacing.lg).transition(.opacity).allowsHitTesting(false)
                    }
                }
                .task { await arrive(reader) }
            }
        }
        .background(OnvoColor.canvas.ignoresSafeArea())
        .bottomActionBar(isVisible: showsPlayBar) {
            if let game = model.game { GamePlayBar(game: game) }
        }
        // The bar takes the title over once it has left the page.
        .navigationTitle(isTitleGone ? model.game.map(GamePageText.title) ?? "" : "")
        .navigationBarTitleDisplayMode(.inline)
        // The bar gets its background together with the title.
        .toolbarBackground(isTitleGone || model.game == nil ? .automatic : .hidden, for: .navigationBar)
        .toolbar {
            GamePageBar(model: model, isGone: isGone) { isBlocking = true }
        }
        .mediaViewer($viewer, from: pictures)
        .replyPrompts(prompts, replies: model.replies)
        .modifier(BlockDialog(isShown: $isBlocking, username: model.game?.creator ?? "") { model.setBlocked(true) })
        .task(id: loginID) {
            // The model must not hold this view, whose state holds the model.
            model.onNotice = { [weak model, toasts = app.toasts] in $0.show(in: toasts, creator: model?.game?.creator ?? "") }
            await model.start(GamePageModel.Login(choices: choices, people: people, rooms: rooms, user: app.status?.user))
        }
        .task(id: isWatching) { if isWatching { await model.watch() } }
        .task(id: visibleListingVersion) {
            guard let version = visibleListingVersion else { return }
            await listing.open(client: app.api.client, game: target.id, version: version, signedIn: app.phase == .signedIn)
        }
        .task(id: model.game?.version) { if let game = model.game, !isGone { play.prefetch(game) } }
        .onChange(of: NetworkStatus.shared.isOnline) { _, isOnline in
            if isOnline { Task { await model.load() } }
        }
    }

    private var isGone: Bool {
        if case .gone = model.phase { return true }
        return false
    }

    /// Another login has other choices, votes and rights.
    private var loginID: [AnyHashable] { [ObjectIdentifier(choices), app.status?.user.id] }

    /// Nobody looks at the page behind a running game, and offline there is nothing to ask.
    private var isWatching: Bool {
        scenePhase == .active && play.stage != .fullScreen && NetworkStatus.shared.isOnline && !isGone
    }

    private var visibleListingVersion: Int? {
        guard OnvoConfig.activityV2, isWatching, target.focus != .play,
              app.phase == .signedIn || app.phase == .guest else { return nil }
        return model.game?.version
    }

    private var showsPlayBar: Bool {
        isPlayGone && !isWriting && !isGone && play.stage != .minimized && model.game != nil
    }

    // MARK: Content

    private enum Mark: Hashable { case ratings, replies }

    @ViewBuilder
    private func content(width: CGFloat, topInset: CGFloat, go: @escaping (Mark) -> Void) -> some View {
        if let game = model.game {
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    GameArtHeader(game: game, width: width, topInset: topInset) { show(game.images.first, of: game) }
                        .mediaViewerSource(game.images.first ?? "", in: pictures)
                    head(game, topInset: topInset, go: go).frame(maxWidth: 720)
                }
                .padding(.bottom, OnvoSpacing.xl)
                .frame(width: width)
                .onArtColors(game.cover, title: GamePageText.title(game))
                sections(game, isWide: width >= 900, topInset: topInset, go: go)
                    .padding(.top, OnvoSpacing.xl)
                    .padding(.bottom, OnvoSpacing.section)
                    .frame(width: width)
                    .pageOverArt()
            }
        } else {
            GamePagePlaceholder(phase: model.phase, isLink: model.isLink, width: width, topInset: topInset) {
                Task { await model.load() }
            }
        }
    }

    /// What the game is and the ways into it, on the colors of its art.
    private func head(_ game: Game, topInset: CGFloat, go: @escaping (Mark) -> Void) -> some View {
        VStack(spacing: 20) {
            GameTitleBlock(game: game, model: model) { go(.ratings) }
                .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView).minY + 40 < topInset } action: { isTitleGone = $0 }
            if isGone {
                GameGoneNote(isLink: game.isLink)
            } else {
                OfflineBanner(tr("games.offline.saved")).padding(.horizontal, -OnvoSpacing.page)
                GameActions(game: game, model: model)
                    .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView).minY + 52 < topInset } action: { isPlayGone = $0 }
            }
        }
        .padding(.horizontal, OnvoSpacing.page)
        .padding(.top, -GameArtHeader.overlap)
    }

    /// Everything else, on the page that slides over the art.
    @ViewBuilder
    private func sections(_ game: Game, isWide: Bool, topInset: CGFloat, go: @escaping (Mark) -> Void) -> some View {
        if isWide {
            HStack(alignment: .top, spacing: OnvoSpacing.lg) {
                VStack(spacing: OnvoSpacing.shelf) {
                    about(game)
                    if !isGone {
                        roomsSection(game)
                        repliesSection(game, topInset: topInset, go: go)
                        more
                    }
                }
                VStack(spacing: OnvoSpacing.shelf) {
                    if !isGone { ratings(game, topInset: topInset) }
                    info(game)
                }
                .frame(width: 360)
            }
            .frame(maxWidth: OnvoSize.wide)
        } else {
            VStack(spacing: OnvoSpacing.shelf) {
                about(game)
                if !isGone {
                    roomsSection(game)
                    ratings(game, topInset: topInset)
                    repliesSection(game, topInset: topInset, go: go)
                }
                info(game)
                if !isGone { more }
            }
            .frame(maxWidth: 720)
        }
    }

    @ViewBuilder
    private func about(_ game: Game) -> some View {
        let description = GamePageText.description(game)
        if !description.isEmpty {
            ExpandableText(text: description).textSelection(.enabled).padding(.horizontal, OnvoSpacing.page)
        }
        GameScreenshots(game: game, pictures: pictures) { show($0, of: game) }
    }

    @ViewBuilder
    private func roomsSection(_ game: Game) -> some View {
        if game.online { GameRoomsSection(game: game).padding(.horizontal, OnvoSpacing.page) }
    }

    @ViewBuilder
    private func ratings(_ game: Game, topInset: CGFloat) -> some View {
        if !game.isLink {
            GameRatingsCard(game: game, model: model)
                .padding(.horizontal, OnvoSpacing.page)
                .scrollMark(Mark.ratings, below: topInset)
        }
    }

    @ViewBuilder
    private func repliesSection(_ game: Game, topInset: CGFloat, go: @escaping (Mark) -> Void) -> some View {
        if !game.isLink {
            GameRepliesSection(game: game, model: model, prompts: prompts, focus: $isWriting, wanted: wanted, highlighted: highlighted) {
                go(.replies)
                isWriting = true
            }
            .padding(.horizontal, OnvoSpacing.page)
            .scrollMark(Mark.replies, below: topInset)
        }
    }

    @ViewBuilder
    private func info(_ game: Game) -> some View {
        VStack(spacing: OnvoSpacing.lg) {
            GameInfoCard(game: game)
            if !model.isCreator {
                OnvoButton(tr(game.isLink ? "games.report.creator" : "games.report.game"), icon: .flag, kind: .plain, size: .small) {
                    router.asMember(.general) { [router] in router.present(.report(ReportTarget(aboutPageOf: game))) }
                }
            }
        }
        .padding(.horizontal, OnvoSpacing.page)
    }

    @ViewBuilder
    private var more: some View {
        if let game = model.game {
            let games = model.moreGames.filter(taps.shows)
            if !games.isEmpty {
                MoreGamesRail(games: games, title: model.areMoreFromCreator
                    ? tr("games.page.moreFrom", ["name": GamePageText.creatorName(game)]) : tr("games.more"), page: game.id)
            }
        }
    }

    // MARK: Moving

    private func refresh() async {
        withOnvoAnimation { isRefreshing = true }
        await model.load()
        withOnvoAnimation { isRefreshing = false }
    }

    private func show(_ picture: MediaItem.ID?, of game: Game) {
        viewer = MediaViewerRequest(GameScreenshots.items(of: game), start: picture)
    }

    private func go(to mark: Mark, _ reader: ScrollViewProxy) {
        withOnvoAnimation { reader.scrollTo(mark, anchor: .top) }
    }

    /// Does once what the link, card or notification asked for.
    private func arrive(_ reader: ScrollViewProxy) async {
        guard !hasArrived, let focus = target.focus else { return }
        // The page is still sliding in.
        try? await Task.sleep(for: .milliseconds(450))
        switch focus {
        case .play:
            guard await until({ model.game != nil || isGone }), let game = model.game, !isGone else { return }
            hasArrived = true
            GameStarter(game: game, app: app).start()
        case .ratings:
            guard await until({ model.game != nil }) else { return }
            hasArrived = true
            go(to: .ratings, reader)
        case .replies(let comment):
            guard await until({ model.game != nil && model.replies.hasAnswered }) else { return }
            hasArrived = true
            guard let comment, model.replies.topComment(holding: comment) != nil else { return go(to: .replies, reader) }
            (wanted, highlighted) = (comment, comment)
            // The row may only just have been added.
            try? await Task.sleep(for: .milliseconds(100))
            withOnvoAnimation { reader.scrollTo(comment, anchor: .center) }
            try? await Task.sleep(for: .seconds(2.5))
            highlighted = nil
        }
    }

    /// Waits for the first answers, but not forever: later the page must not move by itself.
    private func until(_ isReady: () -> Bool) async -> Bool {
        for _ in 0..<150 {
            if Task.isCancelled { return false }
            if isReady() { return true }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return false
    }
}

private extension View {
    /// A place to scroll to that ends up below the bars, which the page runs behind.
    func scrollMark(_ id: some Hashable, below inset: CGFloat) -> some View {
        overlay(alignment: .top) {
            Color.clear
                .frame(height: 1)
                .alignmentGuide(.top) { _ in inset + OnvoSpacing.md }
                .id(id)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

#if DEBUG
#Preview("Game") {
    NavigationStack { GamePageView(target: GameTarget(RoomSamples.games[0])).onvoDestinations() }.previewsApp()
}

#Preview("Arabic, large text") {
    NavigationStack { GamePageView(target: GameTarget(RoomSamples.games[0])).onvoDestinations() }
        .previewsApp()
        .environment(\.locale, Locale(identifier: "ar"))
        .environment(\.layoutDirection, .rightToLeft)
        .environment(\.dynamicTypeSize, .accessibility3)
}
#endif
